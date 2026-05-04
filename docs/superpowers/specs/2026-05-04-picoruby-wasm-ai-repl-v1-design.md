# picoruby-wasm-ai-repl v1: Chrome AI Bindings 探索版 設計書

- **作成日**: 2026-05-04
- **対象 repo**: `github.com/bash0C7/picoruby-wasm-ai-repl`
- **前提**: 動く prototype が既に存在(README 参照)。本 v1 は構造 refactor + Chrome AI API 拡張版

## 1. 目的とゴール

### 1.1 主目的
- **(a) Personal playground の完成度を上げる** — 自分が触って楽しめる REPL に仕上げる
- **(b) 将来の `picoruby-chrome-ai` mrbgem の "種" を consumer 内で育てる** — 本 v1 では gem を切り出さず、consumer (`picoruby-wasm-ai-repl`) 内で実装し、責務と限界を観察する

### 1.2 副目的(過程で育てる)
- **(c) 発表/ブログ素材** — 「Chrome 組み込み AI を Ruby から呼ぶ」「PicoRuby × wasm メタプログラミング」のストーリーを蓄積
- **(d) PicoRuby/mruby VM 内部探検** — task-local `Object#constants` 挙動などの調査結果を `boundary-notes.md` に記録

### 1.3 非目的
- v1 では **mrbgem を切り出さない**(早すぎる抽象化を回避、境界を見つける段階)
- v1 では **AI 補完フローに新 API を組み込まない**(LanguageModel ベースの現状維持。新 API は Ruby から直接呼べる状態まで)
- v1 では **新 UI affordance を作らない**(専用ボタン/モード追加は v3 以降)

## 2. スコープ

### 2.1 Chrome AI API カバー範囲
- **LanguageModel** (Prompt API) — 既存実装を L1 ラッパーへ移行
- **Translator** — 新規追加
- **Summarizer** — 新規追加
- 3 つを同時設計し、共通の Promise/options Hash/streaming パターンを抽出する

### 2.2 露出形式
Ruby API として `ChromeAI::LanguageModel`, `ChromeAI::Translator`, `ChromeAI::Summarizer` を公開。ユーザは REPL 内のスクリプトから自由に組み合わせる。

```ruby
# 想定使用例
session = ChromeAI::LanguageModel.create
puts session.prompt("Hello").to_s

translator = ChromeAI::Translator.create(source: "ja", target: "en")
puts translator.translate("こんにちは").to_s

summarizer = ChromeAI::Summarizer.create(type: "key-points", length: "short")
puts summarizer.summarize(long_text).to_s
```

## 3. アーキテクチャ

### 3.1 5 レイヤー構成
```
┌─────────────────────────────────────────────────────────┐
│ L4: Playground Content (three.js Lib, demo helpers)      │ 入れ替え可能
├─────────────────────────────────────────────────────────┤
│ L3: AI Flow (system prompt, completion pipeline)         │ consumer 固有
│      uses L2 + L1                                         │
├─────────────────────────────────────────────────────────┤
│ L2: REPL Framework (editor/runner/output/persist/observe) │ AI 知らない
├─────────────────────────────────────────────────────────┤
│ L1: ChromeAI Bindings ★ gem 候補 ★                        │ 切り出し対象
│      ChromeAI::LanguageModel/Translator/Summarizer       │
├─────────────────────────────────────────────────────────┤
│ L0: JS Bridge (DOM/wasm/file I/O, bug workaround)        │ JS のみ
└─────────────────────────────────────────────────────────┘
```

### 3.2 各レイヤーの責務

#### L0: JS Bridge (`web/js/`)
- DOM/wasm/file I/O の橋渡し関数群
- picoruby-wasm の JSON escape bug workaround (gsub chain)
- capture-phase キーイベント(Cmd+Shift+Enter)
- PicoRuby module ロード bootstrap
- Ruby から見えない泥仕事の集約場所

#### L1: ChromeAI Bindings (`web/ruby/chrome_ai.rb`) ★
- 3 API の Ruby 流ラッパー
- 内部で `JS.global[:LanguageModel]` 等を呼ぶが、**これを呼ぶのは L1 のみ**
- `.await` / `JS::Bridge.to_js` / streaming `getReader` を Ruby らしく隠す
- 外部依存は L0 のみ(L2 を知らない)
- **将来この層を mrbgem として切り出す**

#### L2: REPL Framework (`web/ruby/repl.rb`)
- エディタ I/O / 実行 / 出力 / 保存・読込 / 観察
- **AI を一切知らない**(これが境界の本質)
- `Repl::Editor`, `Repl::Runner`, `Repl::Output`, `Repl::Persistence`, `Repl::Observer` の各 class

#### L3: AI Flow (`web/ruby/ai_flow.rb`)
- system prompt 設計、コメント検出、補完パイプライン
- L1 + L2 を composer として使う上位層
- v1 では **LanguageModel のみ使用**(現状維持)

#### L4: Playground Content (`web/ruby/playground.rb`)
- three.js demo helper class (`Lib`)
- 将来別ドメインに差し替え可能(audio playground 等)

### 3.3 ロード順序
PicoRuby:wasm に `require` は無いため、複数の `<script type="text/ruby">` タグを HTML に並べて順序ロードする。

```
chrome_ai.rb → repl.rb → ai_flow.rb → playground.rb → boot.rb
```

## 4. ディレクトリ構造

```
picoruby-wasm-ai-repl/
├── README.md
├── LICENSE
├── Rakefile
├── docs/
│   ├── superpowers/specs/2026-05-04-picoruby-wasm-ai-repl-v1-design.md
│   └── boundary-notes.md            # 境界探索の発見ログ(継続更新)
├── web/
│   ├── index.html                   # HTML shell + importmap + script タグのみ
│   ├── style.css
│   ├── server.rb
│   ├── js/                          # L0
│   │   ├── bridge.js                # aireplInsert/Log/RunInMain/LoadFile
│   │   ├── three-setup.js           # three.js scene/camera/renderer/animation
│   │   ├── keys.js                  # capture-phase keyboard
│   │   └── picoruby-loader.js       # wasm load + bootstrap
│   ├── ruby/                        # L1-L4
│   │   ├── chrome_ai.rb             # L1
│   │   ├── repl.rb                  # L2
│   │   ├── ai_flow.rb               # L3
│   │   ├── playground.rb            # L4
│   │   └── boot.rb                  # エントリ点
│   ├── smoke/                       # 結合テスト用スクリプト
│   │   ├── 01-language-model.rb
│   │   ├── 02-translator.rb
│   │   ├── 03-summarizer.rb
│   │   ├── 04-three-demo.rb
│   │   └── 05-save-load.rb
│   └── test_kit/                    # 単体テスト + フレームワーク
│       ├── test_kit.rb              # 自作 minimal test framework
│       └── *_test.rb
```

## 5. ChromeAI モジュール 設計

### 5.1 命名
- トップレベル module は **`ChromeAI`**(コロンなし1階層、シンプル&ユニーク)
- 中身: `ChromeAI::LanguageModel`, `ChromeAI::Translator`, `ChromeAI::Summarizer`

### 5.2 共通パターン(設計圧力で抽出を促す)
3 API ともに共通する流れ:
1. `JS.global[:Xxx].create(options)` で session 生成 → `.await`
2. session 上のメソッド呼び出し → `.await` で結果取得 → `.to_s`
3. (LanguageModel のみ) streaming 版は `getReader().read.await` ループ

これらを 3 クラスに重複実装しないように **`ChromeAI::Session` ような基底/mixin** を試みる。ただし「共通化のしすぎは内部 simple 原則に反する」ので、3 度書いてから抽出する規律で進める。

### 5.3 streaming(LanguageModel のみ)
```ruby
session.prompt_streaming("Hello") do |chunk|
  # チャンクごとに block 実行
end
```
内部: `promptStreaming` → ReadableStream → getReader → loop。AbortController も Ruby から触れる形で露出。

## 6. テスト戦略

### 6.1 単体テスト(t-wada style TDD 必須)
- **自作 minimal test framework** を `web/test_kit/test_kit.rb` に置く
- Picotest API 互換の薄い実装: `assert / assert_equal / assert_not_equal / assert_nil / assert_raise / setup / teardown`
- stub/mock は YAGNI で v1 には含めない
- 実行: ブラウザに専用 test runner ページ(`/test`) もしくは REPL 内で test_kit ロードして実行

### 6.2 結合テスト(自動化)
- Claude Code が `chrome-devtools-mcp` 経由で実ブラウザ操作
- フロー: navigate → editor へ smoke script 投入 → 実行 → output panel / console 読取 → 結果比較 → screenshot
- 各 smoke script の冒頭にコメントで **期待結果** を明記し、人間も MCP も同じ判断ができるようにする

### 6.3 TDD 規律
プロジェクト共通ルール準拠:
- **RED**: 失敗テストのみ commit (`test: add failing spec for <feature>`)
- **GREEN**: 最小実装 commit (`feat: implement <feature> to pass spec`)
- **REFACTOR**: 振る舞い不変の構造改善 commit (`refactor: <what>`)
- 1 サイクル = 3 commit が標準。スキップ可は typo 修正等の自明変更のみ

## 7. v1 完了基準

以下 **全て** を満たした時点で v1 完了:

- [ ] `web/js/`, `web/ruby/` のレイヤー分割が完了
- [ ] L2 が `ChromeAI` を import していない(独立性検証)
- [ ] L1 が `JS.global` 直叩きを L1 内に閉じ込めている(L2 以上で見えない)
- [ ] `ChromeAI::LanguageModel` で REPL から AI 補完が動く(既存機能の退行なし)
- [ ] `ChromeAI::Translator` を Ruby から呼べる(smoke script で確認)
- [ ] `ChromeAI::Summarizer` を Ruby から呼べる(smoke script で確認)
- [ ] save/load .rb / observe / Cmd+Shift+Enter / three.js demo の **全機能が退行なし**
- [ ] smoke script 5 本が **手動 + chrome-devtools-mcp 経由の両方** で通る
- [ ] `docs/boundary-notes.md` に v1 期間の発見(最低 5 件)が記録されている
- [ ] README が新構造に合わせて更新されている

## 8. 既存コードの扱い

- **同一 repo (`picoruby-wasm-ai-repl`) で in-place refactor**、git history 保持
- 既存 `web/index.html` の inline Ruby/JS を段階的に分割し `web/js/*` `web/ruby/*` へ移植
- 段階移植は **テストを先に書いてから**(TDD 規律)
- v0 prototype の動作を退行させない smoke script を最初に整備(レール代わり)

## 9. リスクと対応

### 9.1 picoruby-wasm の既知バグ・制約
README に列挙済の制約は v1 でも継続:
- `String#gsub` の Regexp 引数非対応 → 文字列パターン連鎖で対応
- `defined?` / `Hash#fetch` / `String#reverse` 等の制限 → 使わない
- JSON escape 不完全 → L0 で workaround 集約

### 9.2 task-local Object#constants 問題
v0 で発覚した「`picorb_create_task` 跨ぎで `Object#constants` が task-local view を返す」問題は **v1 でも未解決**として残し、`Repl::Observer` は JS 側の session log regex parse でクラス名収集する現行アプローチを維持する。トレース知見は `boundary-notes.md` に追記。

### 9.3 Chrome AI API の不安定性
- LanguageModel: 比較的安定
- Translator/Summarizer: 一部 GA だが API 形が変わる可能性あり
- `boundary-notes.md` に「API 仕様変更で壊れた箇所」も記録、将来の gem 切り出し時に教訓化

## 10. 次サイクルへの引き継ぎ(v1 では作らない)

- **v2**: AI Flow が Translator/Summarizer を活用(日本語コメント英訳→prompt、エラー要約)
- **v3**: UI affordance 追加(Translator/Summarizer 専用ボタンまたはモード)
- **v4**: `boundary-notes.md` ふまえて `picoruby-chrome-ai` を別 repo として cut
- **v5**: picoruby/picoruby ツリーへ upstream PR

### 10.1 別軸: prism による (Pico)Ruby コード解析 (v2 候補)

(Pico)Ruby コードを決定論的に検索・編集する用途で **`@ruby/prism` (npm の WebAssembly 版 prism)** を JS 側 L0 に組み込む。

- **採用理由**: picoruby-wasm を改造せずに consumer 内で完結。AST 走査・編集 API がそのまま使える
- **不採用にした選択肢**:
  - `picoruby-prism` mrbgem は WIP かつ mrubyc バインディングのみ(picoruby-wasm = mruby なので動かん)、`Prism.parse` も prettyprint 文字列を返すだけで AST API なし
- **ユースケース候補**:
  - AI 生成コードの構文エラー事前検出 → ストリーミング中に invalid と分かれば session を destroy せずリトライプロンプト
  - `Repl::Observer` の regex parse を prism AST 走査に置換、より頑健に
  - 「session log 内の `Lib.cube(...)` 呼び出しを全列挙」「特定 method 定義を探して body 抽出」等の決定論的クエリ
- **L0 追加予定**: `web/js/prism-bridge.js` + `window.aireplPrismParse(source)` ヘルパー
- **v1 の boundary-notes.md にすでに finding 記録済**(picoruby-prism の現状)、v2 着手時の判断材料に

## 11. 用語集

| 用語 | 意味 |
|------|------|
| consumer | mrbgem を使う側のアプリ。本プロジェクトでは `picoruby-wasm-ai-repl` |
| 境界 (boundary) | gem として切り出すべき責務範囲。consumer 固有部分との分離線 |
| 境界ノート | `docs/boundary-notes.md`。境界候補を見つけ次第追記する継続文書 |
| smoke script | `.rb` ファイル形式の結合テストシナリオ。`web/smoke/` 配下 |
| picorb_create_task | picoruby-wasm の C 関数。Ruby コードを main mrb_state に新タスクとして注入 |
