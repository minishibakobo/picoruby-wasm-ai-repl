# picoruby-wasm-ai-repl

Chrome の組み込み AI (Gemini Nano / Prompt API) が **PicoRuby × three.js のコードをストリーミング生成** し、ブラウザ内の PicoRuby.wasm が即座に評価して 3D シーンに反映する **ライブコーディング REPL**。

サーバ往復ゼロ・オフライン完結。コメントを書くだけで AI が書いた Ruby が、AI を介さずに 3D 世界を動かす。

## デモの流れ

1. エディタにコメントを書く (`# rotating red cube`)
2. `Cmd/Ctrl+Shift+Enter`
3. ブラウザ内の Gemini Nano が PicoRuby × three.js のコードをストリーミング生成 → カーソル位置に流し込み
4. 生成完了と同時に `picorb_create_task` で評価 → シーン更新
5. `animatedObjects` に push されたメッシュは render loop で自動回転

## 動作要件

- **Chrome 138 以降** (Gemini Nano 同梱版)
- `chrome://flags/#prompt-api-for-gemini-nano` を **Enabled** に
- 必要なら `chrome://flags/#optimization-guide-on-device-model` も Enabled
- 初回はモデルダウンロード (数百MB) あり
- `localhost` で動かす (`file://` では PicoRuby.wasm ロード不可)

公式ドキュメント: https://developer.chrome.com/docs/ai/get-started

## 起動

```bash
ghq get github.com/bash0C7/picoruby-wasm-ai-repl
cd $(ghq root)/github.com/bash0C7/picoruby-wasm-ai-repl
rake server         # http://localhost:8000/
```

ブラウザで `http://localhost:8000/` を開く。CDN 経由で three.js / PicoRuby.wasm が自動ロードされる。status が `ready` になったら準備完了。

## キーバインド

| キー | 動作 |
|------|------|
| `Cmd/Ctrl+Shift+Enter` | エディタが **コメント (`#`) のみ** なら AI 生成 → 全文 eval。実コード混在なら直接 eval |
| `Esc` | AI 生成を中断 |
| Reset Scene ボタン | シーンと output クリア (VM の class 定義はリロードまで残る) |

## 仕組み

### 2-box アーキテクチャ

```
main.js (ES module)              main.rb (PicoRuby:wasm)
─────────────────────            ──────────────────────
three.js scene + animation        class Lib
LanguageModel streaming             def self.cube(color)
isCommentOnly() detection           def self.sphere(color)
window.run(code) → ccall          end
window.insertAt / log / reset
PicoRuby IIFE loader bootstrap
```

`main.js` (1 ファイル) が JS 全部。`main.rb` (1 ファイル) が `class Lib` だけ。あとは `index.html` `style.css` `server.rb` `Rakefile` だけ。

### AI streaming flow

1. コメントのみのテキストで Cmd/Ctrl+Shift+Enter
2. `LanguageModel.create({ systemPrompt: ... })` で session 作成 (lazy / 再利用)
3. `session.promptStreaming(commentText)` → ReadableStream
4. `getReader().read()` ループ → 各 chunk を textarea のカーソル位置に挿入
5. `done` で `window.run(textarea.value)` を呼んで PicoRuby に投入
6. `Esc` で `AbortController.abort()` → ループ break、run しない

### VM 永続化

`picorb_create_task` の各タスクは同じ `mrb_state` を共有する。クラス定義は task 跨ぎで残る。`Lib` は boot 時に定義され、以降の eval から見える。

eval 時のラップ:

```ruby
class Object
  begin
    <あんさんのコード>
  rescue => __e
    JS.global[:_lastError] = __e.class.to_s + ': ' + __e.message
  end
end
```

`class Object; ... end` ラップで、トップレベル `class Foo` 定義が Object 配下に register され、後続 task からも見える。

### 自前ヘルパー追加例

```ruby
class MyStuff
  T = JS.global[:THREE]
  S = JS.global[:scene]
  A = JS.global[:animatedObjects]
  def self.ring(color)
    g = T[:TorusGeometry].new(1, 0.3, 16, 40)
    m = T[:MeshStandardMaterial].new(JS::Bridge.to_js({color: color}))
    mesh = T[:Mesh].new(g, m); S.add(mesh); A.push(mesh); mesh
  end
end
```

リロードまで `MyStuff` は残る。

## ファイル構成

```
picoruby-wasm-ai-repl/
├── README.md
├── LICENSE
├── Rakefile             # rake server
├── .gitignore
├── docs/superpowers/specs/
│   └── 2026-05-04-v2-simple-design.md
└── web/
    ├── index.html       # editor + canvas + output, importmap
    ├── style.css
    ├── main.js          # three.js + AI streaming + key handler + picoruby loader
    ├── main.rb          # class Lib (cube/sphere)
    └── server.rb        # WEBrick dev server
```

## 既知の制約 (PicoRuby:wasm)

エディタで実行する Ruby (AI 生成コード含む) は以下に縛られる。system prompt で抑制してるけど稀に違反が出る。

| 制約 | 症状 | 回避 |
|------|------|------|
| `lambda` / `->` / `proc` 不可 | parse error / NoMethodError | `def self.x` |
| `module_function` がクラスメソッドを露出せん | `NoMethodError: private method` | `def self.x` 直書き |
| `String#gsub` の Regexp 引数 | `undefined method 'length' for Regexp` | 文字列パターン連鎖 |
| `Array#none?` 不在 | NoMethodError | `!array.any?` |
| `Class#name` 不安定 | nil 返却 / error | `.to_s` |
| `defined?` 不可 | parse / runtime error | 明示 nil チェック |
| `Hash#fetch` 不可 | NoMethodError | `hash[:key]` |
| `String#reverse` `String#rjust` 不可 | NoMethodError | 手書き |
| inline `rescue` 不可 | parse error | `begin/rescue/end` |
| `Math::PI` 不在 | NameError | `3.14159` 直書き |
| `<<~` heredoc 怪しい | indent strip 失敗の場合あり | 文字列連結 |
| `picorb_create_task` を Ruby task 内から呼ぶ | 子 task が永遠に実行されへん | `run()` は JS 側からだけ |
| JSON escape 不完全 (`call_method_with_ruby_args`) | 改行 / タブ含み文字列で `JSON.parse` 失敗 | bridge 越しの multi-line 文字列を避ける |
| `Object#constants` が task-local | 別 task の class が見えん風 | `class Object; ...; end` ラップ (`run()` で自動) |

## デモアイデア

- `# rotating red cube`
- `# 5 spheres in a row, rainbow colors`
- `# wireframe icosahedron`
- `# torus knot with metallic material`
- `# grid of cubes, each different height`

## 関連

- [PicoRuby.wasm](https://github.com/picoruby/picoruby/tree/master/mrbgems/picoruby-wasm)
- [Chrome Built-in AI / Prompt API](https://developer.chrome.com/docs/ai)
- [three.js](https://threejs.org/)

## License

MIT
