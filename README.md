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
| `Ctrl+Enter` | コメントから AI 補完 → 全文 eval → シーン反映 |
| `Esc` | AI 生成を中断 |
| `Ctrl+L` | シーンと出力をリセット（メッシュ全削除） |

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

## アーキテクチャ

```
┌────────────────────── Chrome ──────────────────────┐
│                                                      │
│  ┌─ HTML editor ─┐    ┌─── three.js scene ───┐    │
│  │ # red cube    │    │   ┌──────────┐        │    │
│  │ ▮             │    │   │  ☐ rotating  │        │    │
│  └───────┬───────┘    │   └──────────┘        │    │
│          │             └──────────▲────────────┘    │
│          │ Cmd+Enter              │                 │
│          ▼                        │                 │
│  ┌──── PicoRuby.wasm ────┐        │                 │
│  │  AIRepl module         │        │                 │
│  │   ├─ ensure_session  ──┼──► LanguageModel        │
│  │   │                   │     (Gemini Nano)        │
│  │   ├─ promptStreaming  │     ◄── stream chunks    │
│  │   ├─ insert_at_cursor │                          │
│  │   └─ Sandbox#eval ────┼──► JS.global[:scene]──┐ │
│  └────────────────────────┘                       │ │
│                                                    │ │
│       Generated Ruby:                              │ │
│         JS.global[:THREE][:Mesh].new(...) ─────────┘ │
│         JS.global[:scene].add(mesh)                  │
└──────────────────────────────────────────────────────┘
```

JavaScript は **3つのスクリプトのみ**:
1. three.js セットアップ（scene / camera / renderer / animation loop）
2. ブリッジヘルパー（`aireplInsert`, `aireplResetScene`）
3. PicoRuby.wasm ローダー

アプリ全ロジック・UI ハンドリング・AI 連携・コード eval は全部 PicoRuby 上の Ruby で動く。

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

`picoruby-sandbox` の `Sandbox#compile + execute + wait` で隔離スコープに評価:

```ruby
sb = Sandbox.new
sb.compile(code) && sb.execute
sb.wait(timeout: 10_000)
sb.result   # 評価値
sb.error    # 例外（あれば）
```

評価された Ruby の中から `JS.global[:scene].add(mesh)` などが呼ばれて、render loop が次フレームで描画する。

## 制約・既知の落とし穴

### picoruby-wasm 側のバグ workaround
- **JSON エスケープ不足**: `call_method_with_ruby_args` (mrbgems/picoruby-wasm/src/mruby/js.c) が `"` と `\` しか JSON エスケープしないため、改行やタブ含み文字列を JS に渡すと `JSON.parse` が失敗する。本プロジェクトでは Ruby 側で `gsub("\n", ' ')` を連鎖適用、ストリーミングチャンクは JS::Object ref のまま JS ヘルパーに直接渡すことで回避。
- **Regexp 引数非対応**: PicoRuby の `String#gsub` は Regexp を受け付けへん（"undefined method 'length' for Regexp"）。文字列パターン連鎖で対応。

### PicoRuby (mruby) の制約
- `defined?` / `Hash#fetch` / `String#reverse` / inline `rescue` / `proc` / `lambda` / `Math::PI` は使えへん（or 不安定）
- AI 生成コードがこれらを使うと runtime error になる。system prompt で抑制してるけど稀に出る → 出力パネルにエラー表示
- Sandbox は外側のローカル変数を参照できへん（隔離スコープ）

### その他
- AbortController で `Esc` キャンセルしても picoruby-wasm の await 機構が AbortError を綺麗に伝搬せえへん場合がある
- Origin Trial 不要のローカル実験向け

## ファイル構成

```
picoruby-wasm-ai-repl/
├── README.md
├── LICENSE                 # MIT
├── Rakefile                # rake server
├── web/
│   ├── index.html          # HTML + three.js + インライン Ruby
│   ├── style.css
│   └── server.rb           # WEBrick dev server
└── docs/                   # （拡張用）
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
