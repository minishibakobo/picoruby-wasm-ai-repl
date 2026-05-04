# picoruby-wasm-ai-repl v2 — Simplification Design

**Goal:** Drastically simplify v1 (~25 files, 5-layer architecture) into a 2-file web layer where PicoRuby:wasm owns orchestration logic and JS is a thin shim for three.js + DOM + IIFE bootstrap.

**Architecture:** `web/main.rb` defines `class Lib` (cube/sphere) and `class App` (boot, key dispatch handlers, AI streaming, comment detection, session lifecycle, status updates). `web/main.js` owns three.js scene + animation loop + IIFE picoruby loader + a small DOM-helper surface (`window.setStatus`, `window.log`, `window.insertAt`, `window.resetScene`, `window.run`, `window.scheduleRun`).

**Tech Stack:** Three.js 0.166.1 (CDN ESM via importmap), `@picoruby/wasm-wasi` IIFE loader (CDN), Chrome built-in `window.LanguageModel` (Prompt API / Gemini Nano), WEBrick dev server.

---

## Why this design

v1 (5-layer Ruby + 4-file JS + TestKit + 5 smokes) was over-engineered. The first v2 cut moved AI orchestration entirely into JS because v1's Ruby-orchestrated path hit the **nested-`picorb_create_task`** problem: synchronous calls to `picorb_create_task` from inside a running Ruby task silently never execute (boundary-notes finding).

This v2 design takes the project name seriously ("picoruby-wasm-ai-repl") and pushes orchestration back into Ruby, while breaking the nested-task constraint with a `setTimeout(0)` escape hatch (`window.scheduleRun`):

1. JS key handler → `picorb_create_task("App.handle_run")` → T1
2. T1 Ruby `App.handle_run` runs (AI streaming, status updates, etc.)
3. T1 Ruby calls `JS.global.scheduleRun(textarea_value)`, which queues a `setTimeout(0)` callback that will fire `picorb_create_task` for the user code from JS event-loop context (no longer "inside" T1)
4. T1 returns
5. JS event loop ticks the setTimeout callback → T2 created → user code executes

This keeps Ruby in charge of business logic while JS owns only the unavoidable parts (three.js setup, DOM manipulation, picoruby ABI, escape-hatch for nested scheduling).

---

## File Map

### Create
- `web/main.js` — three.js scene + animation loop + DOM helpers + `window.run` / `window.scheduleRun` ABI + key handler shim + IIFE picoruby loader
- `web/main.rb` — `class Lib { cube, sphere }` and `class App { boot, handle_run, reset, comment_only?, stream_then_schedule, SYSTEM_PROMPT }`

### Rewrite
- `web/index.html` — slim shell with importmap, editor textarea, canvas, output div, Reset button, status indicator
- `web/style.css` — minimal dark layout
- `README.md` — demo description, requirements, key bindings, two-box architecture, PicoRuby:wasm constraints summary

### Keep / Fix
- `web/server.rb` — port resolution: prefer `ENV['PORT']` over `ARGV[0]` so `rake server[PORT]` works when ARGV is mangled by rake
- `Rakefile`, `.gitignore`, `LICENSE`

### Delete
- `web/js/`, `web/ruby/`, `web/test/`, `web/test_kit/`, `web/smoke/` (entire dirs)
- `docs/boundary-notes.md`, `docs/integration-test-protocol.md`
- `docs/superpowers/plans/2026-05-04-picoruby-wasm-ai-repl-v1.md`
- `docs/superpowers/specs/2026-05-04-picoruby-wasm-ai-repl-v1-design.md`

History preserved by tag `v1`.

---

## JS surface (intentionally minimal)

```
window.THREE / window.scene / window.animatedObjects   refs for Ruby
window._aiAborted                                       boolean abort flag
window.setStatus(text, cls)                             DOM #status updater
window.log(text, kind)                                  DOM #output appender
window.insertAt(ta, text)                               textarea cursor insert
window.resetScene()                                     dispose meshes + clear output
window.run(code)                                        sync ccall picorb_create_task (no auto-status)
window.scheduleRun(code)                                setTimeout(0) → ccall (escape from Ruby task) + auto-status 'ready' on success
```

JS key handler:
```js
editor.addEventListener('keydown', (e) => {
  if (cmd_shift_enter) { e.preventDefault(); window.run('App.handle_run'); }
  else if (escape)     { window._aiAborted = true; }
}, true);
```

JS reset button:
```js
document.getElementById('btn-reset').addEventListener('click', () => window.run('App.reset'));
```

Wrapper template (built by `buildWrap(code, autoStatusReady)` in JS):
```ruby
class Object
  begin
    <user code or App.method_call>
    JS.global.setStatus('ready', 'ready')   # only if autoStatusReady=true
  rescue => __e
    JS.global.log(__e.class.to_s + ': ' + __e.message, 'error')
    JS.global.setStatus('error', 'error')
  end
end
```

`window.run` (autoStatusReady=false) is used for App.* internal dispatch — those manage their own status. `window.scheduleRun` (autoStatusReady=true) is used for user code via the AI flow's final step.

---

## Ruby surface (the meat)

```
class Lib
  def self.cube(color); end
  def self.sphere(color); end
end

class App
  @@session = nil
  SYSTEM_PROMPT = "..."

  def self.boot                          # called once on page load via window.run('App.boot')
    setStatus('ready', 'ready')
    log("Prompt API not available...") if JS.global[:LanguageModel].nil?
  end

  def self.handle_run                    # called from JS key handler
    text = editor.value
    if comment_only?(text)
      stream_then_schedule(text, editor)
    elsif text.strip.length > 0
      setStatus('running…', 'busy')
      JS.global.scheduleRun(text)        # escape + auto-ready
    end
  end

  def self.reset                         # called from JS reset button
    JS.global.resetScene
    @@session.destroy if @@session  rescue nil   # session destroy may fail in some Chrome states
    @@session = nil
    setStatus('ready', 'ready')
  end

  def self.comment_only?(text)           # split lines; non-blank line not starting with '#' → false
    ...
  end

  def self.stream_then_schedule(comment_text, editor)
    return log_and_set_error("Prompt API not available") if JS.global[:LanguageModel].nil?
    setStatus('generating…', 'busy')
    JS.global[:_aiAborted] = false
    @@session ||= JS.global[:LanguageModel].create(JS::Bridge.to_js({systemPrompt: SYSTEM_PROMPT})).await

    move_cursor_to_end(editor); ensure_trailing_newline(editor)
    reader = @@session.promptStreaming(comment_text).getReader

    loop do
      break if (aborted = JS.global[:_aiAborted] == true)
      chunk = reader.read.await
      break if chunk[:done] == true
      JS.global.insertAt(editor, chunk[:value]) if chunk[:value]
    end
    reader.releaseLock

    if aborted
      setStatus('aborted', '')
    else
      setStatus('running…', 'busy')
      JS.global.scheduleRun(editor.value)
    end
  end
end
```

(Pseudo-code condensed; actual main.rb ~140 lines.)

---

## PicoRuby:wasm constraints honored

- No `lambda` / `->` / `proc`. Use `def self.x` (all class methods).
- No `module_function`.
- No inline `rescue` (use `begin/rescue/end`).
- No `Array#none?` (use `!any?` or explicit loop).
- No `Class#name` (use `.to_s`).
- `String#gsub` with Regexp forbidden.
- No `defined?`, `Hash#fetch`, `String#reverse`, `String#rjust`, `Math::PI`.
- No `<<~` heredoc (use string concat).
- `class Object\n…\nend` wrap applied automatically by JS bootstrap and by `window.run` / `window.scheduleRun`.

---

## Boot sequence

1. JS module loads → three.js scene + helpers initialized
2. JS DOMContentLoaded → wires keydown + reset button (just dispatch shims)
3. JS `bootPicoRuby()`:
   - Collects `<script type="text/picoruby">` tags, fetches sources
   - Concatenates and wraps in `class Object\n…\nend`, injects as `<script type="text/ruby">`
   - Loads IIFE `https://cdn.jsdelivr.net/npm/@picoruby/wasm-wasi@latest/dist/init.iife.js`
   - Polls `window.picorubyModule.ccall` (30s timeout)
   - Calls `window.run('App.boot')`
4. T0 (App.boot task): sets status `ready`, logs LanguageModel availability message if API missing

---

## Manual smoke (browser, post-implementation)

Verified states:
- Page loads → status flips `ready` (Ruby App.boot ran) ✓
- LanguageModel undefined → info message in output ✓
- `Lib.cube(0xff3333)` direct dispatch → animatedObjects 0→1, status `ready` (proves scheduleRun escape works) ✓
- Multi-line `Lib.cube + Lib.sphere` → 0→2 ✓
- `nonexistent_method_xyz` → red error in output, status `error` ✓
- Comment-only with no AI → "Prompt API not available" error path ✓
- Reset Scene → meshes 0, output cleared, AI session destroyed, status `ready` ✓

Not yet verified (Chrome flag dependent):
- AI streaming end-to-end
- Esc abort

---

## Risks

- **scheduleRun escape** — empirically verified that `setTimeout(0) → ccall picorb_create_task` from Ruby task context spawns a child task that DOES execute. v1's failed nested-task case was synchronous; the setTimeout breaks synchrony.
- **Class variable persistence** — `@@session` survives across `picorb_create_task` invocations because all tasks share the same `mrb_state`. Confirmed by `@@session.nil?` check working correctly across handle_run calls.
- **`window._aiAborted` polling** — Ruby checks `JS.global[:_aiAborted]` once per `reader.read` iteration. Chunk granularity → at most 1 chunk delay between Esc press and abort.
- **`server.rb` ARGV vs ENV** — fixed: `port = (ENV['PORT'] || ARGV[0] || 8000).to_i` so rake invocation works.
- **`bootPicoRuby` 30s timeout** — added; surfaces "PicoRuby load timeout" if CDN fails or IIFE breaks.
