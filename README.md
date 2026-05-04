# picoruby-wasm-ai-repl × three.js

Chrome の組み込み AI（Gemini Nano / Prompt API）が **three.js を操作する Ruby コードをストリーミング生成**し、ブラウザ上の PicoRuby.wasm が即座に評価して 3D シーンに反映する **ライブコーディング REPL**。

サーバー往復ゼロ・オフライン完結・プライバシー完結のメタプログラミング遊び場。
コメントを書くだけで、AI が書いた Ruby が、AI を介さずに 3D 世界を動かす。

## デモの流れ

1. エディタにコメントを書く（例: `# rotating red cube`）
2. `Ctrl+Enter`（macOS は `Cmd+Enter`）
3. ブラウザ内の Gemini Nano が **PicoRuby × three.js** のコードをストリーミング生成 → カーソル位置に流し込み
4. 生成完了と同時に `Sandbox#compile + execute` で評価 → シーンに即反映
5. メッシュは自動で回転（`animatedObjects` に push されたものは render loop で自動アニメ）

## キー操作

| キー | 動作 |
|------|------|
| `Cmd/Ctrl+Shift+Enter` | コメントあれば AI 補完 → 全文 eval、無ければそのまま eval |
| `Esc` | AI 生成を中断 |
| Reset Scene ボタン | シーンと出力をクリア（VM の def はリロードまで残る） |

## 永続化の挙動 — "汚染" できる

ユーザコードは `picorb_create_task` 経由で main `mrb_state` に新タスクとして注入される。これにより:

- **クラス定義は task 跨ぎで永続定着する**
- **トップレベル `def` とトップレベル定数は task 跨ぎで見えへん**（lexical scope のため）

なので、ヘルパーは class でまとめるパターンが基本:

```ruby
# Run #1
class Lib
  T = JS.global[:THREE]
  S = JS.global[:scene]
  A = JS.global[:animatedObjects]
  def self.cube(color)
    g = T[:BoxGeometry].new(1, 1, 1)
    m = T[:MeshStandardMaterial].new(JS::Bridge.to_js({color: color}))
    mesh = T[:Mesh].new(g, m); S.add(mesh); A.push(mesh)
    mesh
  end
end
```

```ruby
# Run #2 以降は何度でも呼べる
Lib.cube(0xff3333)
m = Lib.cube(0x33ccff); m[:position].set(2, 0, 0); m
```

リロードするまで `Lib` は VM に残る。「自分が育てたクラス」が積み上がっていく感覚。

## 動作要件

- **Chrome 138 以降**（Gemini Nano 同梱版）
- `chrome://flags/#prompt-api-for-gemini-nano` を **Enabled**（multilingual 推奨）に
- 必要なら `chrome://flags/#optimization-guide-on-device-model` も Enabled
- 初回は数百MB のモデルダウンロードあり
- ローカル `localhost` で動かす（`file://` では PicoRuby.wasm のロードに失敗する）

公式ドキュメント: https://developer.chrome.com/docs/ai/get-started

## 起動

```bash
ghq get github.com/bash0C7/picoruby-wasm-ai-repl
cd $(ghq root)/github.com/bash0C7/picoruby-wasm-ai-repl

rake server         # http://localhost:8000/
```

ブラウザで `http://localhost:8000/` を開く。CDN 経由で three.js / PicoRuby.wasm が自動ロードされる。

## アーキテクチャ (v1: 5 レイヤー)

```
┌──────────── L4 Playground (web/ruby/playground.rb)
│             デモ用デフォルト Lib (cube/sphere ヘルパー)
├──────────── L3 AI Flow    (web/ruby/ai_flow.rb)
│             system prompt + comment→completion パイプライン
├──────────── L2 REPL       (web/ruby/repl.rb)
│             Editor / Runner / Output / Persistence / Observer
│             ※ L1 ChromeAI への参照ゼロ (mrbgem 化候補境界の証拠)
├──────────── L1 ChromeAI   (web/ruby/chrome_ai.rb)
│             LanguageModel / Translator / Summarizer + BaseSession
│             JS.global の AI API に触れるのはこのレイヤーだけ
├──────────── L0 JS bridge  (web/js/*.js)
│             three-setup / bridge / keys / picoruby-loader
└──────────── boot.rb       (web/ruby/boot.rb)
              DOM ハンドラ wiring + Playground.install + status flip
```

各 Ruby ファイルは `<script type="text/picoruby" src="...">` として宣言され、`web/js/picoruby-loader.js` がまとめて fetch して `class Object` ラップで 1 task として PicoRuby に注入する。

## ChromeAI module

L1 で 3 つの API を Ruby らしいシンクロ呼び出しに揃える:

```ruby
# LanguageModel (Prompt API)
session = ChromeAI::LanguageModel.create
puts session.prompt("Hello").to_s

session.prompt_streaming("Count to 3.") do |chunk|
  print chunk
end
session.destroy

# Translator (ja -> en)
t = ChromeAI::Translator.create(sourceLanguage: "ja", targetLanguage: "en")
puts t.translate("こんにちは")
t.destroy

# Summarizer (key-points, short)
s = ChromeAI::Summarizer.create(type: "key-points", length: "short")
puts s.summarize(long_text)
s.destroy
```

`ChromeAI::BaseSession` が共通の `initialize(@js)` / `destroy` を提供。各サブクラスは API 固有のメソッド (`prompt` / `translate` / `summarize`) を定義する。

## テスト

### ユニットテスト (TestKit)

`web/test_kit/` に self-built の最小テストフレームワーク。`http://localhost:8000/test/` でブラウザ実行。

```
SmokeTest: pass=6 fail=0 error=0
ChromeAILanguageModelTest: pass=3 fail=0 error=0
ChromeAITranslatorTest: pass=3 fail=0 error=0
ChromeAISummarizerTest: pass=3 fail=0 error=0
ReplPersistenceTest: pass=4 fail=0 error=0
TOTAL: pass=19 fail=0 error=0
```

### スモーク (`web/smoke/`)

| ファイル | 内容 |
|--|--|
| `01-language-model.rb` | LanguageModel sync prompt + streaming |
| `02-translator.rb` | Translator ja→en round-trip |
| `03-summarizer.rb` | Summarizer key-points |
| `04-three-demo.rb` | Lib.cube/sphere visual + animatedObjects 数 |
| `05-save-load.rb` | Repl::Persistence format/parse 対称性 |

実行プロトコルは [`docs/integration-test-protocol.md`](docs/integration-test-protocol.md) を参照。Claude Code から chrome-devtools-mcp で自動実行できる。

## 仕組みのキモ

### Chrome 組み込み AI を Ruby から呼ぶ

PicoRuby.wasm の `JS.global` 経由で `window.LanguageModel` に到達できる。Promise は `.await` で同期的に待てる:

```ruby
session = JS.global[:LanguageModel].create.await
result  = session.prompt("Hello").await.to_s
```

### ストリーミングを Ruby のループで受ける

`promptStreaming` が返す `ReadableStream` を `getReader().read.await` で 1 チャンクずつ取得:

```ruby
reader = session.promptStreaming(prompt).getReader
loop do
  chunk = reader.read.await
  break if chunk[:done] == true
  JS.global.aireplInsert(editor, chunk[:value])
end
```

### 生成コードをその場で eval して three.js に反映

最初は `picoruby-sandbox` の Sandbox を使ってたけど、**1 インスタンスあたり 1 回しか compile/execute せえへん**制約があり、再利用すると 2 回目以降が静かに壊れる（result が常に nil、side effect も走らへん）。

そこで Emscripten の Module 経由で **C 関数 `picorb_create_task` を直接叩く**方式に切り替えた:

```js
// JS helper
window.aireplRunInMain = function(textarea) {
  return window.picorubyModule.ccall(
    'picorb_create_task', 'number', ['string'], [textarea.value]
  );
};
```

これで毎 Run のコードが main `global_mrb` の新タスクとしてキューに積まれる。全タスクが同じ VM を共有するんで、`class Foo` が永続定着する。

## 制約・既知の落とし穴

### picoruby-wasm 側のバグ workaround
- **JSON エスケープ不足**: `call_method_with_ruby_args` (mrbgems/picoruby-wasm/src/mruby/js.c) が `"` と `\` しか JSON エスケープしないため、改行やタブ含み文字列を JS に渡すと `JSON.parse` が失敗する。本プロジェクトでは Ruby 側で `gsub("\n", ' ')` を連鎖適用、ストリーミングチャンクは JS::Object ref のまま JS ヘルパーに直接渡すことで回避。
- **Regexp 引数非対応**: PicoRuby の `String#gsub` は Regexp を受け付けへん（"undefined method 'length' for Regexp"）。文字列パターン連鎖で対応。

### PicoRuby (mruby) の制約
- `defined?` / `Hash#fetch` / `String#reverse` / inline `rescue` / `proc` / `lambda` / `Math::PI` は使えへん（or 不安定）
- `String#gsub` は **Regexp 引数を受け付けへん**（"undefined method 'length' for Regexp"）。文字列指定で連鎖させる
- AI 生成コードがこれらを使うと runtime error になる。system prompt で抑制してるけど稀に出る → 出力パネルにエラー表示

### Task 跨ぎのスコープ
- `picorb_create_task` の各タスクは同じ `global_mrb` を共有するけど、タスクのトップレベル `def` と定数代入はそのタスク内に閉じる
- 永続させたいヘルパーは class 定義に閉じ込める必要がある

### その他
- AbortController で `Esc` キャンセルしても picoruby-wasm の await 機構が AbortError を綺麗に伝搬せえへん場合がある
- Origin Trial 不要のローカル実験向け

## ファイル構成 (v1)

```
picoruby-wasm-ai-repl/
├── README.md
├── LICENSE                 # MIT
├── Rakefile                # rake server
├── docs/
│   ├── boundary-notes.md           # 実装で見つけた境界・upstream issue 候補
│   ├── integration-test-protocol.md # chrome-devtools-mcp で smoke を回す手順
│   └── superpowers/                # 設計仕様 (specs/) と実装プラン (plans/)
└── web/
    ├── index.html          # ローダーのみのスリムシェル
    ├── style.css
    ├── server.rb           # WEBrick dev server
    ├── js/
    │   ├── three-setup.js          # L0: three.js scene / animation loop
    │   ├── bridge.js               # L0: JS↔Ruby ブリッジ + DOM helper
    │   ├── keys.js                 # L0: キャプチャフェーズ key handler
    │   └── picoruby-loader.js      # L0: PicoRuby.wasm ローダー
    ├── ruby/
    │   ├── chrome_ai.rb            # L1: ChromeAI bindings
    │   ├── repl.rb                 # L2: REPL framework (L1 非依存)
    │   ├── ai_flow.rb              # L3: AI Flow
    │   ├── playground.rb           # L4: 既定の Lib (cube/sphere)
    │   └── boot.rb                 # entry: DOM wiring + ready 表示
    ├── test/
    │   └── index.html              # TestKit ブラウザ runner
    ├── test_kit/                   # 自前のミニ test framework
    │   ├── test_kit.rb
    │   ├── test_kit_test.rb
    │   ├── chrome_ai_test.rb
    │   └── repl_test.rb
    └── smoke/                      # 5 smoke スクリプト (01..05)
```

## デモアイデア

- `# rotating red cube` （上記の例）
- `# 5 cubes in a row, each different color`
- `# wireframe icosahedron`
- `# torus knot with normal material`
- `# particles floating around` （難易度高）
- `# custom shader: rainbow gradient cube` （要シェーダー知識）

## 関連

- [PicoRuby.wasm](https://github.com/picoruby/picoruby/tree/master/mrbgems/picoruby-wasm)
- [Chrome Built-in AI APIs](https://developer.chrome.com/docs/ai)
- [picoruby-sandbox](https://github.com/picoruby/picoruby/tree/master/mrbgems/picoruby-sandbox)
- [three.js](https://threejs.org/)

## License

MIT
