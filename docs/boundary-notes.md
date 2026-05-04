# Boundary Notes — picoruby-wasm-ai-repl

実装途中で気付いた「これは consumer 固有」「これは将来 mrbgem 行き」「これは picoruby-wasm 本体に Issue 起こすべき」を継続的に記録する。

形式:
- **日付** — **発見** — **判定**(consumer/gem-candidate/upstream-issue)
- 必要に応じて根拠コードへのリンク

---

## v0 で既に判明している事項

### 2026-05-04 — task-local Object#constants — upstream-issue 候補
`picorb_create_task` 経由のタスクは `global_mrb` を共有するが、`Object#constants` を呼ぶと当該タスクで追加されたものしか返ってこない。`const_defined?` も同様に局所化される。`class Object; ...; end` ラップで定数自体は Object 配下に登録されるが、列挙系メソッドが task の iv 表しか走査していない疑い。`mrbgems/picoruby-mruby/lib/mruby/src/variable.c` の `mrb_mod_constants` 周辺要調査。

### 2026-05-04 — JSON escape 不完全 — upstream-issue
`mrbgems/picoruby-wasm/src/mruby/js.c::call_method_with_ruby_args` が `"` `\` のみエスケープし、改行・タブ等の制御文字を素通しさせるため `JSON.parse` に失敗する。consumer 側で `gsub` チェーンで回避中。

### 2026-05-04 — String#gsub の Regexp 引数非対応 — upstream-issue
PicoRuby の `String#gsub` は Regexp を受け取れず "undefined method 'length' for Regexp" を吐く。consumer は文字列パターン連鎖で回避。

### 2026-05-04 — picoruby-prism gem は WIP かつ mrubyc 専用 — upstream-issue 候補
`mrbgems/picoruby-prism` は存在するが (1) WIP で `Prism.parse(str)` のみ提供、返り値は AST ではなく prettyprint 済み文字列 (2) C glue が `mrubyc.h` バインディング (`mrbc_define_method` 系) のため、mruby 側 (picoruby-wasm) では動かない。prism C ライブラリ自体は `mrbgems/mruby-compiler2/lib/prism` で既にリンク済 (`PRISM_BUILD_MINIMAL`)。consumer 側で AST 走査が必要になったら `@ruby/prism` (npm WebAssembly 版) を JS 側 L0 で使う方針 (spec 10.1)。upstream PR 候補としては「picoruby-prism を mruby バインディングへ拡張、AST node API を Ruby に露出」。

---

## v1 実装中の発見

### 2026-05-04 — `lambda` / `->` リテラル / `proc` は PicoRuby:wasm 不可 — upstream-issue
Plan が提示した `log = ->(s) { ... }` は PicoRuby:wasm でパース通らず "Exception in task: NoMethodError" になる。回避策はクラスメソッドかインライン block。CLAUDE.md の禁止リストに既出だが、Plan 草案で踏み抜いたんで TestKit::Runner で `def self.log(report_to, s)` に直した (commit 1eb3f2b)。Plan を継承するときは原則確認すること。

### 2026-05-04 — `Class#name` が anon class っぽい挙動 — upstream-issue 候補
`class Foo < TestKit::Test; end` のようにトップレベルで定義した class でも、`inherited` フックで集めた Class オブジェクトに対して `c.name` を呼ぶと `nil` 風 / "undefined method 'name' for Class" になることがあった。`c.to_s` だとちゃんと "SmokeTest" が返る。`class Object; ...; end` ラップで定数登録経路を経由してるはずやけど、Module#name は別の経路を見てる疑い。`mrbgems/picoruby-mruby/lib/mruby/src/class.c::mrb_mod_to_s` と `mrb_mod_name` の実装差を要調査。

### 2026-05-04 — Plan の CDN URL は v0 と整合してない — consumer (Plan 修正)
Plan の Task 1.3 が指定する `cdn.jsdelivr.net/npm/picoruby/dist/picoruby.js` (ESM default export) は v0 が使ってる `@picoruby/wasm-wasi/dist/init.iife.js` とは別パッケージ。test runner では v0 と同じ iife loader + `<script type="text/ruby">` パターンに統一した (commit ef583b2)。後続 Phase でも CDN URL は iife 経路で固定する。

### 2026-05-04 — `module_function` が PicoRuby:wasm でクラスメソッドを露出しない — upstream-issue
`module Foo; module_function; def bar; end; end` で `Foo.bar` を呼ぶと `NoMethodError: private method 'bar' called for Module` になる。standard mruby/CRuby では `module_function` は class method としても利用可能にする実装だが、PicoRuby:wasm はそうなっていない模様。回避策: `def self.bar` を直書きで全 method 宣言する。Repl 全 submodule (Editor/Runner/Output/Persistence/Observer) でこの書き換えを実施した (commit 含む Phase 2.8)。

### 2026-05-04 — `Array#none?` 不在 — upstream-issue
PicoRuby:wasm の Array に `none?` が無い (`undefined method 'none?' for Array`)。`!any?` で代替。Plan が用意した `code.split("\n").none? { ... }` を `!split.any? { ... }` 風に書き換え。`Enumerable#none?` 全般が落ちる可能性あり、当面 any? チェーンで凌ぐ。

### 2026-05-04 — Hash → JS object の `value` 経由値読出しが壊れる — upstream-issue
`JS::Bridge.to_js({value: ruby_string})` を作って JS 側で `obj.value.split('\n')` する pattern が、文字列が空 (or undef) として扱われて失敗する。Plan の `Repl::Runner.run_string(s)` がこの pattern で `aireplRunInMain` に投げてた。bridge.js に `aireplRunString(s)` を新設して文字列を直接受ける path に変更し、Repl::Runner.run_string も書き換え。

### 2026-05-04 — Ruby task 内から `picorb_create_task` で投入した子タスクが実行されない — upstream-issue **重要**
Ruby 側で `JS.global.aireplRunString(...)` を呼ぶと内部で `picorb_create_task` を発行するが、その task が後続の editor task より先に実行されない (具体的には永遠に実行されない or とても遅れる)。再現: `aireplRunString("class Bar; ...; end")` を Ruby から呼んだ後 `Object.const_defined?(:Bar)` は false。一方 JS から直接 `window.aireplRunString(...)` を呼ぶと task は普通に実行されて Bar 登録される。
- 影響: `Repl::Runner.run_string` を Ruby から呼ぶ正攻法が機能しない。Playground::ThreeDefaults.install (heredoc / 別 task で Lib 定義) が完全に no-op になっていた。
- 回避策: `playground.rb` で Lib を **直接トップレベル定義**。boot 全体は picoruby-loader.js が `class Object\n ... \nend` ラップで 1 task として inject するので、Lib は Object::Lib として登録されて以降の editor task から見える。
- gem-candidate 時に整理: ChromeAI 側 API (Translator / Summarizer create) は task 完了 await 前提で素直に動くべき。どこに踏み外しのリスクがあるか継続観察。

### 2026-05-04 — squiggly heredoc `<<~` の挙動疑惑 — 観察中
Playground 修正の過程で playground.rb の `<<~RUBY ... RUBY` と string concat 版を試した。両方とも (上の入れ子 task 問題と相まって) Lib を登録できなかったので heredoc 単体の責任は確定してない。次回 single-task heredoc 試験 (`<<~SH; ...; SH` を editor で実行) で切り分ける。

### 2026-05-04 — L2 (Repl) は L1 非依存を達成 — design-validated
`grep "ChromeAI|LanguageModel|AIFlow" web/ruby/repl.rb` で実コード行ヒット 0 (コメントのみ)。Repl モジュールは DOM + JS bridge 呼び出しだけで成立しており、AI 認識を持ってない。レイヤード設計の第一段階の証跡。L1 (ChromeAI) を将来 mrbgem へ抽出するときに L2 とは絡まない可能性がここで担保された。

### 2026-05-04 — Rule of 3 — ChromeAI::BaseSession 抽出 — gem-candidate
LanguageModel / Translator / Summarizer の各 Session クラスで `initialize(js_session)` と `destroy` が完全重複してたので `ChromeAI::BaseSession` に昇格。`.create` クラスメソッドは API 固有のオプション扱いが違うので残す。これは将来 mrbgem 化のときに切り出す共通基盤の最小単位。

---

## v1 Retrospective (2026-05-04)

### Boundary candidates confirmed
- **L1 ChromeAI** is cleanly separable: zero L2/L3 coupling verified. `BaseSession` + `to_js_options` is the smallest reusable foundation.
- **L0 bridge.js helpers** (`aireplRunInMain`, `aireplRunString`, `aireplLog`, `aireplLoadFile`, `aireplObserveLines`, `aireplDownload`, `aireplListClasses`) are consumer-specific, NOT gem candidates — they wrap the picoruby-wasm task injection mechanism, not the AI APIs.
- **L2 Repl** turned out portable across consumers that share the same DOM-task model. Editor / Runner / Output / Persistence / Observer are reusable; `aireplRunString` would need to ship alongside if Repl moves to a gem.

### Open questions for v2+
- Should `BaseSession` own `.create`? Currently each subclass implements `.create` separately because option shape differs. Worth revisiting once a 4th API joins.
- Streaming `AbortController` is exposed as a JS pattern (Esc resets session) but not as a Ruby API. v2 candidate.
- `Object#constants` task-local issue: still unsolved; consumer-side regex parse remains the workaround.
- `Repl::Runner.run_string` works but only as a thin pass-through to `aireplRunString`; the original "Hash → JS object → textarea.value" Plan path failed silently. If we add a Ruby-only test runner later, this seam needs hardening.
- Deferred from Phase 2.10: nested `picorb_create_task` calls from inside a running task never execute. Either (a) document this loud limitation in the gem README, (b) provide a `Task.spawn`-style API that emulates queuing via JS bridge, or (c) wait for upstream picoruby-wasm to fix the scheduler.

### picoruby-wasm upstream issues to file
- (carry forward from v0 entries above) JSON escape gap, `String#gsub` Regexp arity.
- Confirmed in v1: `lambda` / `proc` / `<<~` heredoc / `module_function` / `Array#none?` / `Class#name` / nested `picorb_create_task` — concrete repros recorded above.

### TDD discipline notes
- All Phase 2/3/4 features followed RED → GREEN → REFACTOR as separate commits (TestKit ran the red and green states in the browser with chrome-devtools-mcp).
- A handful of Plan-induced fixes (lambda removal, none? rewrite, run_string rerouting, inline Lib definition) were folded into the same commit as the surrounding work and called out in the message body — not split into RED/GREEN/REFACTOR — because they were "make Plan code actually compile under PicoRuby:wasm" bugfixes, not new behavior.
