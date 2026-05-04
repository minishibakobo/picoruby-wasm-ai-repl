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

picoruby-wasm + Chrome 内蔵 LanguageModel を組み合わせた REPL を作り、AI 生成コードを editor に流し込んで実行する仕組み(章 1)、その手法の限界の言語化(章 2)、そこから「観察+言語化なら向くのでは」という仮説への転換(章 3)、その仮説を検証する Memory Inspector の実装(章 4)、評価(章 5)、次の山(章 6)、という構成で進めます。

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
