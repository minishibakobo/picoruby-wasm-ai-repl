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
