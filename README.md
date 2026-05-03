# picoruby-wasm-ai-repl

Chrome の組み込み AI（Gemini Nano / Prompt API）が Ruby コードを生成し、ブラウザ上の PicoRuby.wasm が即実行する **ライブコーディング REPL**。

サーバー往復ゼロ・オフライン完結・プライバシー完結のメタプログラミング遊び場。

## デモの流れ

1. エディタにコメントを書く（例: `# 1 から 20 までの素数を返す`）
2. `Ctrl+Enter`（macOS は `Cmd+Enter`）
3. ブラウザ内の Gemini Nano が Ruby コードをストリーミング生成 → カーソル位置に流し込み
4. 生成完了と同時に `Sandbox#eval` で実行 → 結果が右パネルに出る

## キー操作

| キー | 動作 |
|------|------|
| `Ctrl+Enter` | カーソル位置で AI 補完 → 全文 eval |
| `Esc` | AI 生成を中断 |
| `Ctrl+L` | 出力パネルクリア |

## 動作要件

- **Chrome 138 以降**（Gemini Nano 同梱版）
- `chrome://flags/#prompt-api-for-gemini-nano` を **Enabled** に
- 必要なら `chrome://flags/#optimization-guide-on-device-model` も Enabled
- 初回は数百MB のモデルダウンロードあり
- ローカル `localhost` で動かす（`file://` では PicoRuby.wasm のロードに失敗する）

公式ドキュメント: https://developer.chrome.com/docs/ai/get-started

## 起動

```bash
ghq get github.com/bash0C7/picoruby-wasm-ai-repl
cd $(ghq root)/github.com/bash0C7/picoruby-wasm-ai-repl

bundle install      # rake のみ
rake server         # http://localhost:8000/
```

ブラウザで `http://localhost:8000/` を開いたら、PicoRuby.wasm が CDN から自動ロードされる。

## アーキテクチャ

```
┌──────────────────── Chrome (browser) ────────────────────┐
│                                                            │
│  HTML/CSS  ◄────────── DOM ────────────┐                  │
│                                          │                  │
│  ┌──── PicoRuby.wasm ─────────┐       JS Glue              │
│  │                              │       (init.iife.js,      │
│  │  AIRepl module (Ruby)        │        ~ 1 行のローダ)    │
│  │   ├─ ensure_session          │                            │
│  │   ├─ complete_at_cursor      │                            │
│  │   │   └─ promptStreaming    │                            │
│  │   │       ◄─── ReadableStream ───── Gemini Nano (LLM)   │
│  │   └─ run_editor_content                                 │
│  │       └─ Sandbox.new.eval                              │
│  └──────────────────────────┘                              │
└────────────────────────────────────────────────────────────┘
```

JavaScript は **CDN ローダー1行のみ**。アプリ全ロジック・UI ハンドリング・AI 連携・eval まで全部 PicoRuby.wasm 上の Ruby コードで動く。

## 仕組みのキモ

### Chrome 組み込み AI を Ruby から呼ぶ

PicoRuby.wasm の `JS.global` 経由で `window.LanguageModel` に到達できる。Promise は `.await` で同期的に待てる:

```ruby
session = JS.global[:LanguageModel].create.await
result  = session.prompt("Hello").await.to_s
```

### ストリーミングを Ruby のループで受ける

`promptStreaming` が返す `ReadableStream` を `getReader().read.await` で1チャンクずつ取得:

```ruby
reader = session.promptStreaming(prompt).getReader
loop do
  chunk = reader.read.await
  break if chunk[:done] == true
  insert_at_cursor(chunk[:value].to_s)
end
```

### 生成コードをその場で eval

`picoruby-sandbox` の `Sandbox#compile + execute + wait` で隔離スコープに評価:

```ruby
sb = Sandbox.new
sb.compile(code) && sb.execute
sb.wait(timeout: 10_000)
sb.result   # 評価値
sb.error    # 例外（あれば）
```

## 制約・既知の落とし穴

- **mruby ベースなので CRuby 全機能ではない**: `defined?` / `Hash#fetch` / 一部 String メソッド / inline `rescue` / `proc` / `lambda` などは未対応。AI への system prompt でこの制約を伝えとる。
- Sandbox は外側のローカル変数を参照できへん（隔離スコープ）。生成コードで完結させる前提。
- AbortController で `Esc` キャンセルしても、既にストリーム入った分のテキストは残る（`Ctrl+Z` で戻して）。
- Origin Trial 不要のローカル実験向け。本番デプロイは別途検討。

## ファイル構成

```
picoruby-wasm-ai-repl/
├── README.md
├── LICENSE                 # MIT
├── Rakefile                # rake server
├── web/
│   ├── index.html          # HTML + インライン Ruby コード
│   ├── style.css
│   ├── server.rb           # WEBrick dev server
│   └── src/ruby/           # （v1 では未使用、拡張用ディレクトリ）
└── docs/                   # （拡張用）
```

## 関連

- [PicoRuby.wasm](https://github.com/picoruby/picoruby/tree/master/mrbgems/picoruby-wasm)
- [Chrome Built-in AI APIs](https://developer.chrome.com/docs/ai)
- [picoruby-sandbox README](https://github.com/picoruby/picoruby/tree/master/mrbgems/picoruby-sandbox)

## License

MIT
