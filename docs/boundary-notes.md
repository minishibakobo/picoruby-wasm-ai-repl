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

(ここに追記していく)
