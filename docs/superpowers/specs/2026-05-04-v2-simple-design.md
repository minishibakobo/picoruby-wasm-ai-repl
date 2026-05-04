# picoruby-wasm-ai-repl v2 — Simplification Design

**Goal:** Drastically simplify v1 (~25 files, 5-layer architecture) into a 2-file web layer where JS owns AI streaming and Ruby owns helpers.

**Architecture:** `web/main.js` does three.js + LanguageModel streaming + key handling + PicoRuby loader. `web/main.rb` defines `class Lib` (cube/sphere) only. No layer naming, no test framework, no smokes, no Translator/Summarizer/Persistence/Observer.

**Tech Stack:** Three.js 0.166.1 (CDN ESM via importmap), `@picoruby/wasm-wasi` IIFE loader (CDN), Chrome built-in `window.LanguageModel` (Prompt API / Gemini Nano), WEBrick dev server.

---

## Why this simplification

v1 layered into L0..L4 (4 JS files + 5 Ruby files) plus TestKit + 5 smokes + 2 docs. Most of that served no demo function. Critically, v1 ran the AI streaming loop inside a Ruby task, then tried to fire `picorb_create_task` from inside that running task to execute the generated code. PicoRuby:wasm silently drops nested-task calls (boundary-notes finding). v1 worked around this with a `JS.global.aireplRunString` rerouting hack.

v2 collapses this: AI streaming lives in JS. After the stream completes, JS calls `window.run(textarea.value)` directly. `picorb_create_task` is never called from inside a Ruby task. The whole class of problems disappears.

---

## File Map

### Create
- `web/main.js` — three.js scene + LanguageModel streaming + key handlers + picoruby loader (single ES module)
- `web/main.rb` — `class Lib { def self.cube; def self.sphere }` only

### Rewrite
- `web/index.html` — slim shell with importmap, editor textarea, canvas, output div, Reset button, status indicator
- `web/style.css` — minimal dark layout
- `README.md` — demo description, requirements, key bindings, two-box architecture, PicoRuby:wasm constraints summary

### Keep as-is
- `web/server.rb`, `Rakefile`, `.gitignore`, `LICENSE`

### Delete
- `web/js/` (entire dir)
- `web/ruby/` (entire dir)
- `web/test/`, `web/test_kit/`, `web/smoke/` (entire dirs)
- `docs/boundary-notes.md`
- `docs/integration-test-protocol.md`
- `docs/superpowers/plans/2026-05-04-picoruby-wasm-ai-repl-v1.md`
- `docs/superpowers/specs/2026-05-04-picoruby-wasm-ai-repl-v1-design.md`

History is preserved by tag `v1`.

---

## Constraints carried forward (from v1 boundary-notes)

The following PicoRuby:wasm constraints govern both the `class Lib` source and any AI-generated code:

- No `lambda` / `->` / `proc`. Use `def self.x`.
- `module_function` does not expose class methods. Use `def self.x`.
- `Array#none?` absent. Use `!array.any?`.
- `Class#name` unstable. Use `.to_s`.
- `String#gsub` rejects Regexp argument. Chain string-pattern gsubs.
- No `defined?`, `Hash#fetch`, `String#reverse`, `String#rjust`, inline `rescue`.
- `<<~` heredoc behavior uncertain. Use string concatenation.
- `picorb_create_task` from inside a running Ruby task silently never executes — design constraint that drives the JS-orchestration choice.
- `class Object\n...\nend` wrap is required around any code injected via `picorb_create_task`. Top-level class definitions otherwise disappear when tasks complete.
- ABI: `Module.ccall('picorb_create_task', 'number', ['string'], [wrapped])`.
- IIFE loader: `https://cdn.jsdelivr.net/npm/@picoruby/wasm-wasi@latest/dist/init.iife.js`. After load, it executes any `<script type="text/ruby">` in the DOM. Custom `<script type="text/picoruby">` is collected by `main.js` instead.

These will be summarized as a "Known limitations" table in README.md.

---

## main.js structure (six numbered sections)

1. Three.js scene, camera, renderer, lights, GridHelper, animation loop using `animatedObjects` array. Exposes `window.scene`, `window.THREE`, `window.animatedObjects` for Ruby access.
2. `window.run(code)`, `window.insertAt(ta, text)`, `window.log(text, kind)`, `window.resetScene()` — the JS surface called from Ruby and from this file.
3. `isCommentOnly(text)` — split by `\n`, return true if every non-blank line starts with `#` and there is at least one such line.
4. `runWithAI(commentText, textarea)` — lazy-create one `LanguageModel` session reused across runs. Stream chunks via `getReader().read()`. Insert chunks at end of textarea. On done, call `window.run(textarea.value)`. Esc aborts via `AbortController`.
5. Key handlers — capture-phase `preventDefault` for `Cmd/Ctrl+Shift+Enter` to block native shortcuts; bubble-phase logic that branches on `isCommentOnly`. Esc aborts. Reset button click handler.
6. `bootPicoRuby()` — collect `<script type="text/picoruby">` tags, fetch sources, wrap in `class Object\n…\nend`, inject as `<script type="text/ruby">`, then inject IIFE loader script, then poll for `window.picorubyModule.ccall` and flip status to ready.

### `window.run` wrapping

```js
const wrapped =
  "class Object\n" +
  "  begin\n" +
  cleaned + "\n" +
  "  rescue => __e\n" +
  "    JS.global[:_lastError] = __e.class.to_s + ': ' + __e.message\n" +
  "  end\n" +
  "end\n";
```

After `ccall`, a 200 ms `setTimeout` polls `window._lastError` and surfaces it to the output panel via `window.log(..., 'error')`. This is the only error surface (PicoRuby task queue has no completion callback).

### Markdown fence stripping

AI sometimes emits ```` ```ruby ``` ```` fences despite the system prompt. `window.run` strips any line matching `/^```/` before wrapping.

---

## main.rb structure

```ruby
require 'js'

class Lib
  T = JS.global[:THREE]
  S = JS.global[:scene]
  A = JS.global[:animatedObjects]

  def self.cube(color)
    g = T[:BoxGeometry].new(1, 1, 1)
    m = T[:MeshStandardMaterial].new(JS::Bridge.to_js({color: color}))
    mesh = T[:Mesh].new(g, m)
    S.add(mesh); A.push(mesh); mesh
  end

  def self.sphere(color)
    g = T[:SphereGeometry].new(0.7, 16, 16)
    m = T[:MeshStandardMaterial].new(JS::Bridge.to_js({color: color}))
    mesh = T[:Mesh].new(g, m)
    S.add(mesh); A.push(mesh); mesh
  end
end
```

The whole file is wrapped by `bootPicoRuby` in `class Object\n…\nend`, registering `Lib` as `Object::Lib` so it survives across editor tasks.

---

## index.html structure

```html
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <title>picoruby-wasm-ai-repl</title>
  <link rel="stylesheet" href="style.css">
  <script type="importmap">
  { "imports": { "three": "https://cdn.jsdelivr.net/npm/three@0.166.1/build/three.module.js" } }
  </script>
</head>
<body>
  <div id="header">
    <span id="title">picoruby-wasm-ai-repl</span>
    <span class="hint"><kbd>Cmd/Ctrl+Shift+Enter</kbd> run &nbsp; <kbd>Esc</kbd> abort</span>
    <button id="btn-reset">Reset Scene</button>
    <span id="status">loading…</span>
  </div>
  <div id="main">
    <textarea id="editor" spellcheck="false"># rotating red cube
</textarea>
    <div id="right">
      <canvas id="canvas"></canvas>
      <div id="output"></div>
    </div>
  </div>
  <script type="text/picoruby" src="main.rb"></script>
  <script type="module" src="main.js"></script>
</body>
</html>
```

`<script type="text/picoruby">` is collected by `main.js`. `<script type="module">` runs `main.js` as an ES module so `import * as THREE from 'three'` works via importmap.

---

## AI streaming flow

1. User Cmd/Ctrl+Shift+Enter on a comment-only textarea
2. `runWithAI(text, editor)` lazy-creates a `LanguageModel` session with the system prompt
3. `session.promptStreaming(text)` returns a ReadableStream
4. `getReader()` → loop `read()` → each `value` is a string chunk → `window.insertAt(editor, value)` appends at cursor (which is moved to end of textarea before streaming)
5. On `done: true`, call `window.run(editor.value)` to execute the full content
6. Esc fires `abortController.abort()` mid-loop; the loop breaks, `run()` is not called
7. Session is reused across runs (no destroy on abort) — Gemini Nano context accumulates within the page's lifetime

The single session reuse trades context-window growth for reduced per-invocation latency. Page reload resets it.

---

## System prompt for `LanguageModel.create`

```
You write PicoRuby (mruby) code for three.js. Output ONLY Ruby code. No markdown, no prose, no code fences.
The VM is persistent: classes defined in one run survive to the next.
Each run is wrapped in `class Object; ...; end` automatically.

Available helpers (already defined in Lib):
  Lib.cube(color_hex_int)
  Lib.sphere(color_hex_int)

Or raw three.js:
  T = JS.global[:THREE]
  S = JS.global[:scene]
  A = JS.global[:animatedObjects]   # push here for auto-rotation

Color values: integer hex literals only, e.g. 0xff3333.
Identifiers: ASCII only.

FORBIDDEN (causes runtime errors in PicoRuby:wasm):
  defined?  Hash#fetch  String#reverse  String#rjust
  inline rescue  proc  lambda  ->  Math::PI
  String#gsub with Regexp  module_function  Array#none?

Output ONLY the Ruby code, starting from the first line.
```

---

## Build sequence

Phase 1 — scaffold + scene proof: write `index.html`, `style.css`, sections 1+6 of `main.js`, stub `main.rb`. Verify renderer + status flip in browser.

Phase 2 — Lib + manual run: real `Lib.cube`/`Lib.sphere`, sections 2+5 of `main.js` (Cmd+Shift+Enter triggers `window.run` unconditionally). Verify `Lib.cube(0xff3333)` works in editor.

Phase 3 — comment detection: add `isCommentOnly`, branch on it.

Phase 4 — AI streaming: section 4. Verify `# red cube` → streams → runs.

Phase 5 — cleanup: delete all v1 directories, rewrite README.md.

---

## Manual test checklist (browser, post-cleanup)

1. Page loads, status flips to "ready" within ~10 s.
2. `Lib.cube(0x00ff88)` + Cmd+Shift+Enter → green cube rotates.
3. `Lib.sphere(0xff3300)` + Cmd+Shift+Enter → orange sphere appears alongside.
4. Reset Scene → meshes gone, output cleared, grid still rendering.
5. `nonexistent_method` + Cmd+Shift+Enter → red error in output panel.
6. `# rotating red cube` + Cmd+Shift+Enter → status "generating…" → chunks stream → status "running…" → red cube appears.
7. During streaming, Esc → "aborted", no run.
8. Reuse: another generation works without page reload.
9. Mixed `# comment\nLib.cube(0x8800ff)` → runs directly (no AI).
10. Empty editor + Cmd+Shift+Enter → no-op.

---

## Risks

- **`window.LanguageModel` API name** — Chrome 138+ exposes the Prompt API at `window.LanguageModel`. Confirmed working in v1. No fallback to `window.ai.languageModel` per "no defensive code" directive.
- **Streaming chunk format** — assumed incremental string chunks. Confirmed in early 2026 Chrome. If Chrome switches to cumulative, textarea would receive duplicated prefixes. Detect during manual test.
- **`window.picorubyModule` polling** — indefinite poll with no timeout. CDN failure or IIFE break leaves status at "loading…" forever. Acceptable simplicity per directive.
- **Status flip after `run()`** — `ccall` returns immediately, status flips to "ready" before the Ruby task actually executes. Errors are surfaced via 200 ms `_lastError` poll. Same heuristic as v1.

---

## Open question deferred to user

None. Direction is fully approved ("v2 に進んでokよ。… 過去互換や念の為は不要").
