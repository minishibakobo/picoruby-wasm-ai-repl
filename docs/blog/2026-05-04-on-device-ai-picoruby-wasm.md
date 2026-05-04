# Chrome 内蔵 AI で PicoRuby:wasm の REPL を作って、コード生成からメモリ観察まで試した話

## 章 0: 前提知識

### PicoRuby:wasm とは

PicoRuby は組込み向けに作られた軽量な Ruby 実装で、もとは Raspberry Pi Pico などの小さなマイコン用に設計されています。これを WebAssembly にビルドした picoruby-wasm を使うと、ブラウザ上で Ruby のコードがそのまま動きます。MRI Ruby と完全互換ではなく、`Hash#fetch` や `String#reverse`、inline rescue、`defined?` などが省かれています。記述する側はその制約を意識する必要があります。

### Chrome 内蔵 LanguageModel API (Gemini Nano)

Chrome 138 以降、ブラウザ内蔵の on-device LLM である Gemini Nano が `window.LanguageModel` という JS API として利用できるようになりました。`chrome://flags/#prompt-api-for-gemini-nano` を Enabled にし、`chrome://flags/#optimization-guide-on-device-model` を `Enabled BypassPerfRequirement` にした上で、コンポーネントを更新するとモデルがダウンロードされます。

```js
const session = await LanguageModel.create({
  initialPrompts: [{role: 'system', content: '...'}],
  temperature: 0.2, topK: 1
});
const reader = session.promptStreaming('hello').getReader();
```

クラウドへ通信せずに、完全にローカルで text 生成ができるのが特徴です。サイズは数 GB クラスの小型モデルで、能力はクラウドの大型モデルとは比較になりません。

### 本記事の構成

picoruby-wasm + Chrome 内蔵 LanguageModel を組み合わせた REPL を作り、AI 生成コードを editor に流し込んで実行する仕組み(章 1)、その手法の限界の言語化(章 2)、そこから「観察+言語化なら向くのでは」という仮説への転換(章 3)、その仮説を検証する Memory Inspector の実装(章 4)、評価(章 5)、v2.4 で domain config を捨てて Generic Inspector に作り直す話(章 6)、さらに次の山(章 7)、という構成で進めます。

## 章 1: editor を「コンテキスト汚染」する手法と効果

### やりたかったこと

「自然言語コメントを書く → AI が PicoRuby:wasm コードを生成 → そのまま editor に流し込む → 実行されて three.js scene に反映される」という REPL 体験を、外部 API なしで作ること。**生成されたコードが editor の中身になる**点が肝です。AI 出力を別ペインに表示するのではなく、editor の **コンテキストとして注入(=「汚染」)** することで、ユーザは AI の生成結果を手動で編集して再実行できる、という二段階目を引き出せます。

### 手法 1: コメント検出 → AI 起動

`App.handle_run` の入口で、editor の中身が `# ` で始まる行のみで構成されているかを判定します。コメントだけなら AI モード、それ以外は通常実行モード。

```ruby
def self.comment_only?(text)
  has_content = false
  text.split("\n").each do |line|
    stripped = line.strip
    next if stripped.length == 0
    return false if stripped[0] != "#"
    has_content = true
  end
  has_content
end
```

PicoRuby:wasm では inline rescue が使えないので、`if`/`return` を素直に並べた書き方になっています。

### 手法 2: editor への streaming 流し込み

AI の出力は `LanguageModel.promptStreaming(comment_text).getReader()` で chunk 単位に取れます。これを `JS.global.insertAt(editor, chunk)` でカーソル位置にそのまま挿入します。

```ruby
reader = @@session.promptStreaming(comment_text).getReader
loop do
  chunk = reader.read.await
  break if chunk[:done] == true
  v = chunk[:value]
  JS.global.insertAt(editor, v) unless v.nil?
end
```

editor の中身は「コメント + AI 生成コード」になり、これが実行対象として picoruby に投入されます。

### 手法 3: scheduleRun setTimeout(0) escape pattern

AI 生成完了後、続けて生成コードを実行する必要があります。ところが picoruby-wasm の `picorb_create_task` は **既存タスク内から呼ぶと nested task 制約で失敗** することが分かりました。逃げ道として、`setTimeout(() => { picorb_create_task(...) }, 0)` で task ループの外に escape します。

```js
window.scheduleRun = function(code) {
  setTimeout(() => {
    window.picorubyModule.ccall('picorb_create_task', 'number', ['string'], [buildWrap(code, true)]);
  }, 0);
};
```

これで「AI 生成タスク → setTimeout でブレークアウト → 新規タスクで実行」のチェーンが組めます。

### 手法 4: `class Object\n…\nend` wrap

picoruby-wasm では `picorb_create_task` で投入したコードの target_class が固定されません。トップレベル定義のメソッドを呼びたい時、これでは動かない。回避策として、**全コードを `class Object\n…\nend` で包む** ことで target_class を Object に固定します。

```js
function buildWrap(code, autoStatusReady) {
  return "class Object\n" +
    "  begin\n" +
    code + "\n" +
    "  rescue => __e\n" +
    "    JS.global.log(__e.class.to_s + ': ' + __e.message, 'error')\n" +
    "  end\n" +
    "end\n";
}
```

### 手法 5: few-shot を厚く積む

system prompt だけでは Chrome の Nano は markdown ブロックや Python コードをかなりの確率で混ぜてきました。few-shot を 8 例まで厚く積むと、ようやく `# rotating red cube → Lib.cube(0xff3333)` の単純対応が安定して出るようになります。

```ruby
FEW_SHOT_EXAMPLES = [
  {role: "user", content: "# red cube"},
  {role: "assistant", content: "Lib.cube(0xff3333)"},
  {role: "user", content: "# spinning blue sphere"},
  {role: "assistant", content: "Lib.sphere(0x3366ff)"},
  # ... 8 例
]
```

### 効果として得られたこと

- few-shot 範囲内の単純な要求(色違いの cube/sphere、配置)では成功率が高い
- editor に AI 出力が **残る** ので、ユーザが手動で書き換えて再実行できる REPL 性が出る
- 完全に on-device で動く — クラウド API キー不要、オフラインで使える
- 1 リクエストの遅延は数百 ms 程度、stream で出るので体感は速い

ここまでが「動いた話」です。次の章で「動かなかった話」をします。

## 章 2: 動かなかった話 — small model の壁

### 限界 1: few-shot 外で即崩壊

few-shot に無いパターンが来た瞬間、Nano の能力は崩壊します。たとえば「# 赤い三角錐をブルームで輝かせながら回転」というコメントを投げると:

```ruby
Lib.tetrahedron(0x00ff00)
```

`Lib.tetrahedron` というメソッドは存在しません。`NoMethodError: undefined method 'tetrahedron' for Class` が右下に出て止まる、という結末です。「ブルームで輝かせながら」という修飾は完全に無視されています。

### 限界 2: PicoRuby:wasm 固有制約と MRI 知識の混線

Nano の学習データには標準 MRI Ruby と Three.js のコード例が大量に含まれているはずで、生成出力も MRI 前提になりがちです。具体例として:

- `Math.PI` を吐く(MRI なら `Math::PI`、PicoRuby:wasm では Math モジュール自体に PI 定数が無い)
- `Hash#fetch` を使う(PicoRuby では未実装)
- inline rescue (`x rescue nil`) を使う(PicoRuby では構文エラー)

「PicoRuby は標準 Ruby とは違うんだ」を system prompt に書いても、small model は **訓練分布に引っ張られて** 強い指示を上書きします。指示で制約を伝える方法は限界がありました。

### 限界 3: 否定制約はモデルに無視される

最初の system prompt は否定で書いていました:

```
Output ONLY Ruby code. No markdown, no prose, no code fences, no other languages.
```

結果、Python のチュートリアルが markdown コードフェンスで囲まれて出てくる、という見事な無視っぷりでした。LLM、特に small model は **否定制約を理解する能力が弱い** ことが知られています。これを踏まえて全部の指示を肯定 imperative に書き換えました:

```
ALWAYS reply with PicoRuby code. The reply IS Ruby code, plain text, executable as-is.
ALWAYS start the reply with `Lib.`, `[`, `(`, or a Ruby identifier letter.
ALWAYS keep the reply short: 1 line preferred, up to 10 lines maximum.
ALWAYS use `Lib.cube(c)` or `Lib.sphere(c)` where c is a hex integer like 0xff3333.
```

「ALWAYS X」と「ALWAYS Y」を並べると、Python や markdown が混入する確率は劇的に下がりました。 **negation は教えるな、affirmative imperative で示せ** はあらゆる LLM プロンプトに通じます。

### 限界 4: editor 直書き込みは再帰的汚染リスク

「コードを editor に流し込む」設計には危うさがあります。AI が出した誤ったコードが editor に残ったまま次のリクエストを送ると、その誤コードは「過去出力 = 妥当なパターン」として AI のコンテキストに混ざる可能性があります。今回の MVP では明示的に過去出力を context に流し込んでいませんが、ユーザが editor を見て手動で書き換えてから再リクエストするフローは、**AI が "前回の自分の出力" を学習データのように扱う循環** を起こしかねません。

### 限界 5: chrome-devtools-mcp で smoke 自動化できない

Chrome の on-device AI service は、`navigator.webdriver === true` のとき **service is not running** で create を拒否します。これはセキュリティ上の意図的な仕様で、puppeteer / Playwright / chrome-devtools-mcp すべて該当します。AI を呼ぶ部分は **manual な目視 smoke しか許されない**、というのは想定外の制約でした。CI に乗せたかったらモックで代替するしか手がありません。

### 限界の総括

ここまでの試行錯誤で見えたのは:

- **Nano にコード生成を任せるのは、定型 + few-shot で固められる範囲に限る**
- **修飾語が増えると即破綻する** (small model の compositionality limitation)
- **PicoRuby:wasm 固有性は system prompt では伝えきれない** (訓練分布の強さ)
- **否定で書くな、肯定で書け**
- **AI 部分は人間の目で smoke するしかない**

これらの限界を見たうえで、「では Nano が **得意な仕事** は何か?」を問い直す必要が出てきました。次の章はその問いへの回答です。

## 章 3: 仮説の転換 — 観察+言語化なら向くのでは?

コード生成では hallucination が支配的だった Nano ですが、**観察+言語化** のタスクなら能力と用途が噛み合うのではないか、という仮説に行き着きました。三つの軸で整理します。

### 仮説 (a): 観察+言語化仮説

「与えられた構造化データを自然言語で要約する」タスクは、コード生成と性質が違います:

| 軸 | コード生成 | 観察+言語化 |
|---|---|---|
| 出力の正解 | 一意に決まる(間違いは即動かない) | 一意ではない(多少のズレは許容) |
| ハルシネーションのコスト | 致命的(`tetrahedron` で停止) | 軽い(色を「赤」と「赤系」と言ってもユーザが気づける) |
| 必要な事前知識 | PicoRuby:wasm 固有 API | 一般的な英語と数値の読み方 |
| few-shot の効果範囲 | 「同じパターン」しか守れない | 様式を守れば中身は応用が効く |

仮説 (a) の核心は: **モデル能力の上限と、用途の要求精度がフィットする**。

### 仮説 (d): on-device 価値仮説

heap dump、scene graph、変数値、実行履歴 ── これらはすべて **ローカル PC のエフェメラル状態** です。クラウド LLM に送るには:

- 機密性に対する過剰反応(scene の中身を Anthropic / OpenAI に送るのは大袈裟)
- 往復遅延(リアルタイム観察にはミリ秒で帰ってきてほしい)
- API コスト

の三重苦があります。on-device モデルは速度・コスト・プライバシーの三つで合理的です。「**手元の状態を、手元で説明する**」という用途は、本質的に on-device に向きます。

### 仮説 (e): PicoRuby:wasm 固有性の検証

仮説 (a) が成り立つなら、Nano は **observation を read して narration できる** はず。であれば、PicoRuby:wasm 特有の memory model — 標準 MRI とは違う Object/Class 表現、small heap、wasm linear memory 上のレイアウト — を Nano は読めるか? という問いが立ちます。仮説 (e) は (a) の対偶として、「**観察対象が AI の事前知識から外れている時、観察+言語化能力はどの段階で破綻するか**」を測る性格を持ちます。

### 検証アプローチ — 階段構造

3 層の観察対象を準備し、段階的に登ります:

- **(1) Application-level**: アプリ内の Ruby 値、`animatedObjects` の中身。Nano の "Three.js + 数値" の常識で読めるはず → 仮説 (a) の最低保証
- **(2) PicoRuby runtime-level**: VM heap、Class 階層、メモリ使用量。PicoRuby:wasm の固有性が出始める層 → 仮説 (e) の本丸
- **(3) WASM-level**: `Module.HEAPU8` から linear memory の生バイト列。**「raw byte dump を Nano は読めるか?」** という尖った実験 → 失敗してもブログとして成立

このイテレーションでは MVP として (1) のみ実装します。(2)(3) は後続です。次の章では (1) の実装の中身を書きます。

## 章 4: 実装 — Memory Inspector MVP

### 何を観察するか

MVP は (1) Application-level に絞り、その中でも `JS.global[:animatedObjects]` (three.js mesh の配列) の各要素から **type / color / position / scale** を取り出します。最小だけ。

### 構造分離 — 純粋 Ruby と JS bridge

PicoRuby:wasm 固有性はそのままに、**純粋 Ruby 部分は MRI でユニットテストする** という構造を取りました。

- `web/inspector.rb` ── 純粋 Ruby の `Inspector` モジュール: 定数、JSON エンコーダ、color_to_hex、mesh_hash、initial_prompts。JS にアクセスしない。test-unit で MRI 上で単体テストする
- `web/main.rb` ── `App.handle_inspect` で JS bridge ごし(`JS.global[:animatedObjects]`)に値を集めて、純粋 Ruby の Inspector に渡す。ブラウザ内でしか動かない、smoke で検証

```ruby
# web/inspector.rb (抜粋)
module Inspector
  EMPTY_MESSAGE = 'scene is empty — add an object first'

  SYSTEM_PROMPT =
    "ALWAYS describe the given scene snapshot in 2-3 plain English sentences.\n" +
    "ALWAYS report the count of meshes first, then their colors, then notable positions or scales.\n" +
    "ALWAYS write in plain English, no markdown, no code, no JSON in the output.\n" +
    "ALWAYS treat empty input as a non-event and reply briefly."

  def self.encode_json(value)
    # nil/bool/Integer/Float/String/Array/Hash の再帰エンコーダ
    # ...
  end

  def self.mesh_hash(type_str, color_int, px, py, pz, sx, sy, sz)
    {
      type: type_str,
      color: color_to_hex(color_int),
      position: [px, py, pz],
      scale: [sx, sy, sz]
    }
  end
end
```

system prompt は **全部肯定 imperative** で書きました。コード生成で得た教訓そのままです。

### few-shot は 3 例

input(JSON snapshot)→ output(英語 2-3 文)のペアを 3 例:

1. 空: `[]` → "The scene is empty. Nothing has been added yet."
2. 単一: `[{"type":"cube","color":"#ff3333",...}]` → "There is a single red cube at the origin..."
3. 複数: `[ ... 3 cubes ... ]` → "Three cubes in red, green, and blue are arranged..."

### データフロー

```
[Inspect Now ボタン] → window.run('App.handle_inspect')
  ↓
App.handle_inspect (PicoRuby)
  ├─ JS.global[:LanguageModel].nil? なら UNAVAILABLE_MESSAGE 表示
  ├─ collect_app_objects → animatedObjects 走査 → Array<Hash>
  ├─ length == 0 なら EMPTY_MESSAGE 表示
  ├─ Inspector.encode_json で JSON 文字列化
  └─ inspect_stream(snapshot_json)
        ├─ @@inspect_session を lazy create (初回のみ)
        ├─ promptStreaming → reader.read.await ループ
        └─ chunk を JS.global.appendInspect で inspect tab に append
```

ポイントは:

- **inspect 専用 session** を `@@inspect_session` として持つ。コード生成用の `@@session` とは別。few-shot が違うので混ぜたら混乱が増える
- session は **lazy create** で、初回 inspect 時のみ作る。session 作成は数百 ms かかる重い処理
- Reset Scene で `@@inspect_session.destroy` も呼ぶ。残しておくと前の few-shot context が残って予期しない出力が出る

### UI は console pane を tab 化

既存の console (log 出力) ペインを tab 化し、`console` / `inspect` の 2 タブに切り替え可能にしました。`Inspect Now` ボタンを押すと自動的に inspect タブに切り替わります。`#inspect-pane:empty::before` の CSS で「Press Inspect Now to summarize the scene.」のプレースホルダを出しています。

新規 DOM は tab 1 つだけで、既存 layout への影響を最小に抑えました。

### 実装で躓いた点

- `JS.global[:animatedObjects]` の length は `[:length].to_i` で取れるが、型は弱い JS。floor を取る前に `to_f` を経由するなど数値変換に気を使う
- `mesh.material.color.getHex()` を Ruby 側から呼ぶ書き方が `color[:getHex].call.to_i` という JS bridge の作法
- PicoRuby:wasm 固有制約: `String#rjust` が無いので、color hex の zero pad は `while length < 6 ... end` の手書きループで対応

### おまけ: AI に bug を発見させる

最初に通しで動かしたとき、3 つの mesh の色が **全部 "black"** で要約されていました。明らかにおかしい — Lib.cube に渡してた色は赤・緑・青やのに。

調べたら原因は `collect_app_objects` の中の JS bridge 呼び出し。最初は plan に従って:

```ruby
color_int = mat[:color][:getHex].call.to_i
```

と書いていましたが、これが返すのは常に 0 でした。picoruby JS bridge の慣習では、`obj[:method_name]` で関数オブジェクトを取り出して `.call` で呼ぶのではなく、**直接 method-style に呼ぶ**のが正しい:

```ruby
color_int = mat[:color].getHex.to_i
```

これに直したら、AI の出力は「red」「red, green, blue」と正しい色を語り出しました。

おもしろいのは、**bug が AI の挙動として表面化した** 点です。AI 自体は何も間違ってなくて、`#000000` を投げたら "black" と返すのは正解。でも開発者から見ると「色がおかしい」がきっかけで JS bridge の bug に気付ける。 **AI を debug の "嘘発見器" として使う** という副次的な利用パターンが浮かび上がりました。

## 章 5: 評価 — 何が見えて、何が見えなかったか

仮説 (a)(d)(e) を MVP の挙動で評価します。色の bug を fix した後の出力ベースで判定します。

### 評価 1: 観察+言語化仮説 (a) は当たったか

**当たりです。** few-shot 3 例で、3 つの異なる scene 状態に対して妥当な英語 2-3 文が出ました。実際の出力(verbatim):

- 空 scene → `scene is empty — add an object first`
- 単一 cube (`Lib.cube(0xff3333)`) → `There is one cube that is red and located at the origin. It has a default size.`
- 三色 mesh (`Lib.cube(0xff0000); Lib.sphere(0x00ff00); Lib.cube(0x0000ff)`) → `There are three shapes: a red cube, a green sphere, and a blue cube, all centered at the origin. They all have a default scale.`

特筆すべきは、コード生成で見られた hallucination(存在しない API、markdown フェンス、Python 混入)は inspect モードでは観測されませんでした。few-shot を「JSON in / English out」の構造に閉じたこと、temperature を 0.4 に少し緩めたこと(コード生成は 0.2)、出力の "正解" が一意でないことが効いています。

3 つ目の出力は、object の数(3)、形状の種類(cube, sphere, cube)、色(red, green, blue)、位置("all centered at the origin")、スケール("default scale")がすべて正確。Nano は 3 mesh の構造化データを過不足なく英語に転写しました。コード生成では「3 つの cube を rainbow に並べる」を `[0xff0000, 0x00ff00, 0x0000ff].each_with_index do |c, i|; m = Lib.cube(c); m[:position].set(i*1.5-1.5, 0, 0); end` という擬似コードで再現させていたのと比べて、はるかに堅実な働きをしています。

### 評価 2: on-device 価値仮説 (d) は当たったか

**当たりです。** scene の中身は手元の DOM 上のオブジェクト群で、「クラウドに送って何かを得る」必要が一切ない情報です。 全部ローカルで完結する構造は気持ちが良い。 そしてレスポンスは数百 ms で、ストリームで chunk が降ってくる体感はクラウド API より明らかに速い感じがします。

### 評価 3: PicoRuby:wasm 固有性仮説 (e) は触れたか

**触れていません。** MVP は Application-level に絞ったため、観察対象は「Three.js mesh の配列」── これは Nano が当然知っている標準的な世界です。仮説 (e) は本丸である runtime-level / wasm-level に踏み込まないと検証できません。次のイテレーションの宿題です。

### MVP の限界

- **数の精度**: 3 個を「three」と正しく言えますが、20 個並べたら? 100 個? Nano が数を正確に保てる上限は未測定
- **空間関係の解像度**: 「centered at the origin」のような表現は出るが、より複雑な配置(同心円、grid)を出せるかは試していない
- **色の細やかさ**: `#ff3333` を「red」と簡略化してしまう。微妙な色違いを区別する必要がある場合、Nano の語彙では足りないかも
- **多言語**: `expectedOutputs: [{type: 'text', languages: ['en']}]` で英語に絞っています。日本語要約は未対応(Nano は多言語対応だが構成変更が要る)
- **観察パイプラインの正しさが結果を左右する**: 上で書いた色 bug のように、AI の出力品質は **AI に渡すデータの質次第**。 観察+言語化を実装するときは、観察フェーズの正しさの検証が必須

### 何が分かったか

仮説 (a)(d) は MVP の範囲では十分支持されました。Nano にコード生成を任せるのは無理筋でも、scene を観察して言語化させるのはちゃんと使える。**「AI に何を書かせるか」より「AI に何を読ませるか」のほうが、small model の用途として現実的に大きい** ── これが最大の学びです。

加えて副次的に、**AI を debug ツールとして使う** という発想を得ました。observation pipeline が壊れていたら AI の発話がおかしくなる、それで気づける ── テスト不能な領域(JS bridge やリモート API の挙動)で、AI の出力が integration test の代わりになる、という非典型な使い方です。

## 章 6: v2.4 — 真のデバッガーへ、 Generic Inspector に作り直す

### 反省: domain-specific は debugger やない

v2.3 MVP を見せたとき、 ユーザから一刀両断: 「domain ごとの用意は NG。 そんなデバッガーはありえない」。

たしかに、 gdb も lldb も Chrome DevTools も `pp` も、 「scene モード / heap モード」 で分かれてへん。 任意の値を universal に dump、 universal に語る、 だけ。 v2.3 の Inspector は scene mesh から color/position/scale を抜く `mesh_hash` を持っとった ── これは debugger やない、 scene viewer や。

### 4 層の generic pipeline

```
[ Selector ] → [ Universal Walker ] → [ Serializer ] → [ Generic AI Prompt ] → [ Streamer ]
```

universal walker は domain 不問:

- primitive (nil / bool / Number / String) → そのまま
- Array / Hash → 各要素を再帰
- JS::Object → `Object.keys` の own enumerable のみ再帰(prototype chain は無視)
- Ruby object → `instance_variables` で取得した ivar のみ再帰
- depth 制限は **ユーザが UI で指定**、 0 で `'...'` truncate

`mesh_hash` / `color_to_hex` は完全削除。 domain config ゼロ。

### context は user が書く

few-shot もドメイン説明も engine に baked しない。 ユーザが Inspect ボタン押すとき任意言語で context 文字列を書く。 例: 「これは three.js の mesh 配列です」。 AI はその context を「dump の権威ある説明」として扱い、 **同じ言語で** 答える。

UI:

```
[target expression]  Lib::A
[depth] 2  [context (ja/en)] これは three.js の mesh 配列です
[Inspect]
```

button → JS が `App.handle_inspect((Lib::A), 2, "これは three.js の mesh 配列です")` という Ruby code を picoruby に投入。 expression が動的に eval されて値になり、 walker に渡る。 **observation の追加 = コード追加 0 行**。

### 多言語化の壁 — 章 2 の教訓ふたたび

最初の v2.4 で、 日本語 context を渡しても出力は **英語のまま** でした。 system prompt に「同じ言語で返せ」と書いても small model は few-shot に強く引きずられる ── 全部英語の few-shot を見せたら英語しか吐かん。

章 2 の **「small model に否定 / 抽象指示は届かない、 具体例を見せろ」** と同じパターン。 日本語 few-shot pair を 1 個追加:

```ruby
{ role: 'user', content: "これは座標を表します。\n\n{\"x\":1,\"y\":2,\"z\":3}" },
{ role: 'assistant', content: '3 つの数値プロパティ x、y、z を持つオブジェクトで、それぞれ 1、2、3 を保持しています。座標として解釈できます。' }
```

再 smoke 結果(verbatim、 1 mesh の scene + context 「これは three.js の mesh 配列です」):

```
これは three.js で使用される mesh オブジェクトを表す JSON です。
オブジェクトは nested であり、uuid、名前、タイプ、位置、回転、スケールなどのさまざまな
プロパティを含む複雑な構造を持っています。mesh オブジェクトは、geometry と material への
参照を含んでおり、これらはオブジェクトの外観と形状を決定します。
```

✅ 日本語で出る ✅ context (three.js / mesh) を取り込む ✅ 内容も正確(uuid / geometry / material は dump に存在)。

### 実証

- **universal walker + user-supplied context = 任意の値を、 任意の言語で、 AI に narrate させる** debugger 基盤が成立
- domain 知識を engine から完全排除しても精度は保てる(context があれば、 むしろ向上する)
- 多言語対応は **few-shot の "show, don't tell"** で起動する ── system prompt だけでは足りない
- depth knob で user が詳細度を制御 ── small model に「depth N まで read」 と指示するより walker 側で truncate して渡す方が安定

### 残りの宿題

- **cycle detection**: 今は depth-bound で凌ぐ。 cycle が深い structure で stack 食う可能性
- **size guard**: depth だけやと巨大 hash 1 個で爆発。 max keys / max bytes の guard が要る
- **selector の安全性**: 任意 Ruby 式 eval。 single-user dev tool やから sandbox 不要で OK
- **JS::Object の prototype methods**: `Object.keys` は own enumerable のみ。 関数(getHex 等)は出ない。 補強するなら `Reflect.ownKeys` + descriptor 検査

## 章 7: 次の山

MVP が動いた今、3 つの方向があります。

### (B) 観察対象の拡張

`Object.constants` (top-level の定数や class)、例外発生時の backtrace、最後に評価された expression と結果、メソッド呼び出し履歴。これらを別タブとして並べていけば、複数観察対象の inspector に育ちます。タブを増やす実装は今回の MVP 構造に乗っかる範囲で済みます。

### (2) PicoRuby runtime-level — 仮説 (e) の本丸

picoruby-wasm が export している API の範囲で、VM heap や Class 階層、定義済みメソッドの網羅、メモリ使用量などを取り出して Nano に渡します。**Nano が「これは標準 MRI とは違う何か」と認識して読めるか**、それとも MRI の常識に引っ張られて間違った要約を出すか。観察結果は仮説 (e) の直接的な検証になります。

### (3) WASM linear memory dump — 尖った実験

`Module.HEAPU8` から linear memory の生バイト列を切り出し、Nano に raw byte dump を読ませる、という実験。**16 進数の羅列を見せて、PicoRuby のオブジェクトレイアウトを推測できるか?** Nano にとっては完全に未知の構造で、おそらく hallucination まみれの出力が出るでしょう。それでも構いません。「AI は raw bytes を読めなかった」という観測そのものがブログとして価値ある内容です。

### 仮説 (c) の検証 ── AI と決定論ロジックの分業

今回 MVP では「AI = 言語化、可視化(図) = なし」でした。可視化を入れるなら次の問いがあります: **可視化(数値→図)は決定論的ロジックでやり、AI は その上に "気づき・違和感・推測" を置くだけ、が正解か?** `[mesh×3 を箱の枠で描く]` までは js で書き、`「3 つの cube が X 軸に沿って並んでいるが、中央のものだけ材質が違うのが気になる」` を AI が添える。この分業仮説は、観察対象が複雑になる (B)(2)(3) で検証する価値が出てきます。

### まとめ

「AI でコード生成」では small model の限界に殴られましたが、「AI で観察+言語化」では small model でも実用域でした。**手元の状態を、手元のモデルが、その場で言語化する** ── on-device LLM の本領は、コード生成より観察にあるのかもしれません。次のイテレーションでもう少し深いところまで降りていきます。

---

(本記事のソース実装は [github.com/bash0C7/picoruby-wasm-ai-repl](https://github.com/bash0C7/picoruby-wasm-ai-repl) ── domain-specific MVP は v2.3 タグ、 generic 版は v2.4 タグ にあります。)
