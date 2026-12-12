# picoruby-wasm-ai-repl

> ⚠️ **WIP / 実験プロジェクト** ── 2026 年 5 月の数日で書き散らした遊び場。 本番運用は想定外。 仕様は予告なく変わるし、 コミット履歴も整っとらん。

Chrome の組み込み AI (Gemini Nano / Prompt API) で **(1)** PicoRuby × three.js のコードを streaming 生成して即時実行し、 **(2)** 任意の Ruby 値を walk して on-device で自然言語に narrate する、 ライブコーディング REPL + Generic Memory Inspector。

サーバ往復ゼロ・オフライン完結。 全部ブラウザの中だけで動く。

## 2 つの動作モード

### 1. AI コード生成 → 実行

エディタにコメントを書く → `Cmd/Ctrl+Shift+Enter` → Gemini Nano が PicoRuby × three.js コードを stream 生成 → そのまま editor に流し込まれて picoruby-wasm が評価 → 3D シーン更新。

```
# rotating red cube              → Lib.cube(0xff3333)
# 3 cubes in a row rainbow       → [0xff0000, 0x00ff00, 0x0000ff].each_with_index do |c, i|
                                       m = Lib.cube(c); m[:position].set(i*1.5-1.5, 0, 0)
                                     end
```

### 2. Generic Memory Inspector (v2.4+)

inspect tab に **target expression**(任意の Ruby 式)、 **depth**(再帰深さ)、 **context**(任意言語の補足)を入力 → universal walker が値を JSON 化 → on-device LLM が **同じ言語** で narrate。

domain 知識ゼロ ── `Object.constants` でも `JS.global[:animatedObjects]` でも `[1, 2, 3]` でも、 任意の値を inspect できる。

```
target:  Lib::A
depth:   2
context: これは three.js の mesh 配列です
   ↓
> これは three.js で使用される mesh オブジェクトを表す JSON です。
> オブジェクトは nested であり、uuid、名前、タイプ、位置、回転、スケールなどの
> プロパティを含む複雑な構造を持っています。 ...
```

walk 結果の pretty-printed JSON は AI narration の下に並ぶので、 「AI が何を読んで喋ってるか」 が一目で分かる。 `list` ボタンで Top-level constants / Lib namespace / JS.global keys を chip で一覧、 click で target field に流し込み。

## 動作要件

- **Chrome 138 以降** (Gemini Nano 同梱版)
- `chrome://flags/#prompt-api-for-gemini-nano` を **Enabled** に
- `chrome://flags/#optimization-guide-on-device-model` も **Enabled BypassPerfRequirement** に
- 初回はモデルダウンロード(数百 MB)あり、 `chrome://components` の "Optimization Guide On Device Model" が Ready になるまで待つ
- `localhost` で動かす(`file://` では PicoRuby.wasm ロード不可)
- **通常 Chrome 必須** ── chrome-devtools-mcp / puppeteer / Playwright は `navigator.webdriver=true` で LanguageModel API を blocking する

公式: https://developer.chrome.com/docs/ai/get-started

## 起動

```bash
ghq get github.com/minishibakobo/picoruby-wasm-ai-repl
cd $(ghq root)/github.com/minishibakobo/picoruby-wasm-ai-repl
bundle install
bundle exec rake server         # http://localhost:8000/
```

ブラウザで `http://localhost:8000/` を開く。 status が `ready` になったら準備完了。

## キーバインド / UI

| キー / ボタン | 動作 |
|---|---|
| `Cmd/Ctrl+Shift+Enter` | editor が **コメント (`#`) のみ** なら AI 生成 → 全文 eval。 実コード混在なら直接 eval |
| `Esc` | AI 生成 / inspect streaming を中断 |
| **Reset Scene** ボタン | scene と output クリア + 両 AI session destroy |
| inspect tab → `list` ボタン | top-level inspectable 候補を chip で表示、 click で target に流し込み |
| inspect tab → `Inspect` ボタン | target 式を eval → walk → AI narrate (同時に dump tree 表示) |

## 仕組み

### ファイル構成

```
picoruby-wasm-ai-repl/
├── README.md
├── LICENSE
├── Gemfile
├── Rakefile               # rake server / rake test
├── .gitignore
├── docs/
│   ├── blog/2026-05-04-on-device-ai-picoruby-wasm.md   # 7-chapter 振り返り
│   └── superpowers/{specs, plans}/
├── test/
│   ├── helper.rb
│   └── test_inspector.rb  # 34 tests / 97 assertions (test-unit)
└── web/
    ├── index.html
    ├── style.css
    ├── main.js            # three.js + AI streaming + key handler + tab switching
    ├── main.rb            # class Lib + class App (PicoRuby:wasm エントリ)
    ├── inspector.rb       # Inspector module: walker + JSON encoder + prompts
    ├── server.rb          # WEBrick dev server
    └── favicon.svg
```

### AI コード生成 flow

1. editor が comment-only なら AI モード起動
2. `LanguageModel.create({initialPrompts: ...})` で session 作成(lazy / 再利用、 8 個の few-shot 込み)
3. `session.promptStreaming(comment_text).getReader` で chunk 単位 stream
4. 各 chunk を `JS.global.insertAt(editor, chunk)` でカーソル位置挿入
5. 完了 → `JS.global.scheduleRun(editor.value)` → setTimeout(0) escape → 新タスクで eval

### Generic Inspector flow (v2.4+)

```
Inspect ボタン → window.run('App.handle_inspect((<expr>), <depth>, <ctx>)')
  ↓ picoruby が <expr> を eval して値取得
App.handle_inspect(value, depth, ctx)
  ├─ Inspector.dump(value, depth) — universal walker (primitives / Array / Hash / JS::Object / Ruby ivars)
  ├─ Inspector.encode_json(dumped) — pure-Ruby JSON encoder
  ├─ JS.global.setInspectDump(json)  — pretty tree を inspect-pane 下に表示
  └─ Inspector.build_user_message(json, ctx) → @@inspect_session.promptStreaming(msg)
        ├─ chunk → JS.global.appendInspect(text)
        └─ done → setStatus('ready')
```

walker は domain 知識ゼロ:
- primitive(nil/bool/Integer/Float/String) → そのまま
- Array → 各要素を再帰
- Hash → keys を string 化して再帰
- JS::Object → `Object.keys` の own enumerable のみ再帰(prototype chain 無視)
- Ruby object → `instance_variables` で取得した ivar のみ再帰
- depth 制限はユーザが UI で指定、 0 で `'...'` truncate

### `class Object\n…\nend` wrap

`picorb_create_task` で投入したコードの target_class が固定されないので、 **全コードを `class Object\n…\nend` で包む** ことで Object に固定。 `main.js` の `buildWrap` が自動でやる。

### scheduleRun setTimeout(0) escape

`picorb_create_task` を **既存タスク内から** 呼ぶと nested task 制約で動かん。 `setTimeout(() => picorb_create_task(...), 0)` で task ループの外に escape する。

## テスト

```bash
bundle exec rake test     # 34 tests, 97 assertions
```

純粋 Ruby の `Inspector` module は MRI 上で test-unit で単体テスト可能(JS 不要)。 ブラウザ統合は **navigator.webdriver gate** のため通常 Chrome での手動 smoke のみ。

## 設計仕様 / 振り返り

- 設計 spec: `docs/superpowers/specs/2026-05-04-v2.3-memory-inspector-design.md`
- 実装 plan: `docs/superpowers/plans/2026-05-04-v2.3-memory-inspector.md`
- 7 章ブログ草稿(コード生成の手法 → 限界 → 仮説転換 → MVP → 評価 → v2.4 generic 化 → 次の山): `docs/blog/2026-05-04-on-device-ai-picoruby-wasm.md`

## バージョン履歴

| tag | 概要 |
|---|---|
| v1 | 5 層レイヤー over-engineered prototype(全捨て) |
| v2 | 2 ファイル simple 化(main.js + main.rb) |
| v2.1 | orchestration を Ruby 側に寄せる |
| v2.2 | 全肯定 imperative system prompt + few-shot 8 例で Nano 安定化 |
| v2.3 | scene-specific Memory Inspector MVP(mesh の type/color/position/scale) |
| v2.4 | Generic Inspector ── domain 知識ゼロ、 universal walker、 user-supplied context、 ja/en 対応 |
| v2.5 | walk tree pretty-printed display + inspectable list button + 拡大 layout |

## 既知の制約 (PicoRuby:wasm)

エディタで実行する Ruby (AI 生成コード含む) は以下に縛られる:

| 制約 | 回避 |
|---|---|
| `lambda` / `->` / `proc` 不可 | `def self.x` |
| `defined?` 不可 | 明示 nil チェック |
| `Hash#fetch` 不可 | `hash[:key]` |
| `String#reverse` / `String#rjust` 不可 | 手書きループ |
| inline `rescue` 不可 | `begin/rescue/end` |
| `Math::PI` 不在 | `3.14159` 直書き |
| `picorb_create_task` を Ruby task 内から呼ぶ | `setTimeout(0)` で escape |
| `Object.constants` が task-local | `class Object; ...; end` ラップ |

## 関連

- [PicoRuby](https://github.com/picoruby/picoruby) / [picoruby-wasm](https://github.com/picoruby/picoruby/tree/master/mrbgems/picoruby-wasm)
- [Chrome Built-in AI / Prompt API](https://developer.chrome.com/docs/ai)
- [three.js](https://threejs.org/)

## License

MIT
