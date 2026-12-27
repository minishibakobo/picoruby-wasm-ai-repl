# picoruby-wasm-ai-repl

> 実験の project です。本番での利用は想定していません。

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

### 2. Generic Memory Inspector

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
rake server         # http://localhost:8000/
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

### AI コード生成 flow

1. editor が comment-only なら AI モード起動
2. `LanguageModel.create({initialPrompts: ...})` で session 作成(lazy / 再利用、 8 個の few-shot 込み)
3. `session.promptStreaming(comment_text).getReader` で chunk 単位 stream
4. 各 chunk を `JS.global.insertAt(editor, chunk)` でカーソル位置挿入
5. 完了 → `JS.global.scheduleRun(editor.value)` → setTimeout(0) escape → 新タスクで eval

### Generic Inspector flow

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

`main.js` の `buildWrap` は、実行するコードを `class Object … end` と `begin/rescue` で包みます。定数とメソッドは Object に入り、例外は console タブに出ます。

### scheduleRun setTimeout(0) escape

AI が書いたコードは、書いた task の中からではなく、`setTimeout(0)` で別の task にして走らせます。

## テスト

```bash
rake test     # web/inspector.rb を PicoRuby の上で確かめる
rake lint     # CRuby で動くコードの RuboCop (Lint だけ)
```

`picorake` でも同じように動きます。`rake test` は [`pico`](https://github.com/minishibakobo/picoruby-selfhost) を使います。PicoRuby の版は `pico.yml` と `pico.lock` にあり、`web/main.js` が読み込む PicoRuby.wasm がそれと同じ版であることも `rake test` が確かめます。`bundle install` の CRuby は `.ruby-version` の版です。

Gemini Nano を使う生成と narrate は、自動のテストが無く、通常の Chrome で手で確かめます。

コード生成の手法と、その限界から inspector に至るまでの記事の草稿が `docs/blog/` にあります。

## 関連

- [PicoRuby](https://github.com/picoruby/picoruby) / [picoruby-wasm](https://github.com/picoruby/picoruby/tree/master/mrbgems/picoruby-wasm)
- [Chrome Built-in AI / Prompt API](https://developer.chrome.com/docs/ai)
- [three.js](https://threejs.org/)

## License

MIT
