# picoruby-wasm-ai-repl v1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Refactor existing v0 prototype into 5-layer architecture and add `ChromeAI::Translator` / `ChromeAI::Summarizer` Ruby bindings (in addition to `ChromeAI::LanguageModel` extracted from existing `AIRepl`), without regressing any v0 functionality.

**Architecture:** Strict 5-layer split (L0 JS Bridge / L1 ChromeAI Bindings / L2 REPL Framework / L3 AI Flow / L4 Playground Content). The current monolithic `web/index.html` is dissolved into `web/js/*.js` and `web/ruby/*.rb` files. L1 is the future-mrbgem candidate; L2 must not import L1.

**Tech Stack:** PicoRuby:wasm (existing build), three.js (CDN), Chrome built-in AI (LanguageModel/Translator/Summarizer Prompt APIs), Vanilla JS, custom minimal `test_kit` for unit TDD, `chrome-devtools-mcp` for integration TDD.

**Spec:** `docs/superpowers/specs/2026-05-04-picoruby-wasm-ai-repl-v1-design.md`

**TDD discipline (project-wide):** RED → GREEN → REFACTOR are independent commits. Browser-dependent code uses smoke-script-as-test (RED = smoke fails, GREEN = smoke passes). Pure Ruby logic uses `test_kit` unit tests.

---

## Phase 0: Setup & Reset

### Task 0.1: Handle uncommitted v0 work-in-progress

The `web/index.html` has uncommitted changes from a prior session (in-progress restoration of `aireplObserveLines`). They are partially incorporated into the v0 code on disk but not committed. We will rewrite the entire file in this plan, so we stash for safekeeping.

**Files:**
- Stash: `web/index.html` (uncommitted modifications)

- [ ] **Step 1: Verify current branch and state**

```bash
cd /Users/bash/dev/src/github.com/bash0C7/picoruby-wasm-ai-repl
git status
```
Expected: `On branch main`, modified `web/index.html`, no other modifications. Last commit should be `docs: add v1 design spec...`.

- [ ] **Step 2: Stash uncommitted work**

```bash
git stash push -m "v0 in-progress: aireplObserveLines restoration (kept for v1 reference)" web/index.html
```
Expected: stash entry created, working tree clean.

- [ ] **Step 3: Verify clean state**

```bash
git status
git stash list
```
Expected: clean tree, stash list shows the entry.

(No commit needed — git stash is the action.)

### Task 0.2: Create directory skeleton

**Files:**
- Create directories: `web/js/`, `web/ruby/`, `web/smoke/`, `web/test_kit/`, `docs/`

- [ ] **Step 1: Create directories**

```bash
mkdir -p web/js web/ruby web/smoke web/test_kit docs
```
Expected: directories exist.

- [ ] **Step 2: Add `.gitkeep` placeholders so empty dirs are tracked**

```bash
touch web/js/.gitkeep web/ruby/.gitkeep web/smoke/.gitkeep web/test_kit/.gitkeep
```

- [ ] **Step 3: Commit skeleton**

```bash
git add web/js/.gitkeep web/ruby/.gitkeep web/smoke/.gitkeep web/test_kit/.gitkeep
git commit -m "$(cat <<'EOF'
chore: scaffold v1 directory structure (js/ruby/smoke/test_kit)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 0.3: Initialize boundary-notes.md

**Files:**
- Create: `docs/boundary-notes.md`

- [ ] **Step 1: Write initial boundary notes file**

```markdown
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
```

- [ ] **Step 2: Commit**

```bash
git add docs/boundary-notes.md
git commit -m "$(cat <<'EOF'
docs: initialize boundary-notes.md with v0 findings

Carries forward three known constraints (task-local Object#constants,
JSON escape gap, gsub Regexp arity) as starting evidence for the v1
boundary exploration.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Phase 1: test_kit (Unit TDD foundation)

### Task 1.1: test_kit core — RED

**Files:**
- Create: `web/test_kit/test_kit.rb`
- Create: `web/test_kit/test_kit_test.rb`

We TDD test_kit itself: a self-test where `test_kit_test.rb` exercises `TestKit::Test` and asserts the framework's own behavior.

- [ ] **Step 1: Write the failing self-test**

Create `web/test_kit/test_kit_test.rb`:

```ruby
# Self-test for TestKit. Run by loading both files and calling TestKit::Runner.run.
# Expected: all test_* methods report PASS.

class SmokeTest < TestKit::Test
  def test_assert_truthy_passes
    assert(true)
  end

  def test_assert_equal_passes
    assert_equal(1, 1)
  end

  def test_assert_not_equal_passes
    assert_not_equal(1, 2)
  end

  def test_assert_nil_passes
    assert_nil(nil)
  end

  def test_assert_raise_with_matching_class
    assert_raise(StandardError) { raise StandardError, "boom" }
  end

  def test_setup_and_teardown_run
    # tracked via @ivar; setup sets it, teardown clears it
    assert_equal(:setup_ran, @ivar)
  end

  def setup
    @ivar = :setup_ran
  end

  def teardown
    @ivar = nil
  end
end
```

- [ ] **Step 2: Verify RED (no test_kit.rb yet)**

Open browser at `http://localhost:8000/test/` (we'll wire this in Task 1.3).
Expected: page reports load error or `TestKit` undefined. **This is the RED state.**

- [ ] **Step 3: Commit RED**

```bash
git add web/test_kit/test_kit_test.rb
git commit -m "$(cat <<'EOF'
test: add failing spec for TestKit::Test (assert/setup/teardown)

Self-test that exercises the not-yet-implemented test_kit framework.
RED state per t-wada style TDD.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 1.2: test_kit core — GREEN

**Files:**
- Create: `web/test_kit/test_kit.rb`

- [ ] **Step 1: Implement minimal TestKit**

Create `web/test_kit/test_kit.rb`:

```ruby
# Minimal browser-friendly test framework. Picotest-API-compatible subset:
# assert / assert_equal / assert_not_equal / assert_nil / assert_raise / setup / teardown.
# stub/mock are intentionally omitted (YAGNI for v1).

module TestKit
  class AssertionFailed < StandardError; end

  class Test
    def initialize
      @passed = 0
      @failed = []
      @errored = []
    end

    attr_reader :passed, :failed, :errored

    def setup; end
    def teardown; end

    def assert(value, msg = nil)
      raise AssertionFailed, (msg || "expected truthy, got #{value.inspect}") unless value
    end

    def assert_equal(expected, actual, msg = nil)
      return if expected == actual
      raise AssertionFailed, (msg || "expected #{expected.inspect}, got #{actual.inspect}")
    end

    def assert_not_equal(expected, actual, msg = nil)
      return if expected != actual
      raise AssertionFailed, (msg || "expected NOT #{expected.inspect}, got #{actual.inspect}")
    end

    def assert_nil(actual, msg = nil)
      return if actual.nil?
      raise AssertionFailed, (msg || "expected nil, got #{actual.inspect}")
    end

    def assert_raise(klass)
      yield
      raise AssertionFailed, "expected #{klass} to be raised, but nothing was raised"
    rescue AssertionFailed
      raise
    rescue => e
      return if e.is_a?(klass)
      raise AssertionFailed, "expected #{klass}, got #{e.class}: #{e.message}"
    end

    def list_tests
      methods.select { |m| m.to_s.start_with?("test_") }
    end

    def run_all
      list_tests.each do |m|
        begin
          setup
          send(m)
          @passed += 1
        rescue AssertionFailed => e
          @failed << { method: m, message: e.message }
        rescue => e
          @errored << { method: m, message: "#{e.class}: #{e.message}" }
        ensure
          begin
            teardown
          rescue => e
            @errored << { method: m, message: "teardown failed: #{e.class}: #{e.message}" }
          end
        end
      end
      self
    end
  end

  class Runner
    def self.run(report_to: $stdout)
      classes = ObjectSpace.each_object(Class).select { |c| c.ancestors.include?(Test) && c != Test }
      results = classes.map { |c| [c.name, c.new.run_all] }
      total_pass = 0
      total_fail = 0
      total_err = 0
      results.each do |name, test|
        report_to.puts "#{name}: pass=#{test.passed} fail=#{test.failed.size} error=#{test.errored.size}"
        test.failed.each { |f| report_to.puts "  FAIL #{f[:method]}: #{f[:message]}" }
        test.errored.each { |e| report_to.puts "  ERROR #{e[:method]}: #{e[:message]}" }
        total_pass += test.passed
        total_fail += test.failed.size
        total_err += test.errored.size
      end
      report_to.puts "TOTAL: pass=#{total_pass} fail=#{total_fail} error=#{total_err}"
      total_fail + total_err
    end
  end
end
```

Note on `ObjectSpace.each_object(Class)`: PicoRuby supports this via `picoruby-metaprog`. If that gem is not in the wasm build, fall back to a registered-classes approach where `Test.inherited(sub)` records subclasses. **Use the `inherited` hook fallback by default** (more portable):

Replace the `Runner.run` body with:

```ruby
class Test
  @subclasses = []
  def self.inherited(sub)
    @subclasses << sub
  end
  def self.subclasses
    @subclasses
  end
end

class Runner
  def self.run(report_to: $stdout)
    classes = Test.subclasses
    # ... rest same as above
  end
end
```

(Adjust the file to use the `inherited` hook approach. The above structure shows both — keep only the hook-based version for simplicity.)

Final `test_kit.rb`:

```ruby
module TestKit
  class AssertionFailed < StandardError; end

  class Test
    @subclasses = []
    class << self
      attr_reader :subclasses
      def inherited(sub)
        @subclasses ||= []
        @subclasses << sub
      end
    end

    def initialize
      @passed = 0
      @failed = []
      @errored = []
    end

    attr_reader :passed, :failed, :errored

    def setup; end
    def teardown; end

    def assert(value, msg = nil)
      raise AssertionFailed, (msg || "expected truthy, got #{value.inspect}") unless value
    end

    def assert_equal(expected, actual, msg = nil)
      return if expected == actual
      raise AssertionFailed, (msg || "expected #{expected.inspect}, got #{actual.inspect}")
    end

    def assert_not_equal(expected, actual, msg = nil)
      return if expected != actual
      raise AssertionFailed, (msg || "expected NOT #{expected.inspect}, got #{actual.inspect}")
    end

    def assert_nil(actual, msg = nil)
      return if actual.nil?
      raise AssertionFailed, (msg || "expected nil, got #{actual.inspect}")
    end

    def assert_raise(klass)
      yield
      raise AssertionFailed, "expected #{klass} to be raised, but nothing was raised"
    rescue AssertionFailed
      raise
    rescue => e
      return if e.is_a?(klass)
      raise AssertionFailed, "expected #{klass}, got #{e.class}: #{e.message}"
    end

    def list_tests
      methods.select { |m| m.to_s.start_with?("test_") }
    end

    def run_all
      list_tests.each do |m|
        begin
          setup
          send(m)
          @passed += 1
        rescue AssertionFailed => e
          @failed << { method: m, message: e.message }
        rescue => e
          @errored << { method: m, message: "#{e.class}: #{e.message}" }
        ensure
          begin
            teardown
          rescue => e
            @errored << { method: m, message: "teardown failed: #{e.class}: #{e.message}" }
          end
        end
      end
      self
    end
  end

  class Runner
    def self.run(report_to: nil)
      log = ->(s) {
        if report_to.nil?
          JS.global.aireplLog(s)
        else
          report_to.puts(s)
        end
      }
      results = Test.subclasses.map { |c| [c.name, c.new.run_all] }
      total_pass = 0; total_fail = 0; total_err = 0
      results.each do |name, t|
        log.call("#{name}: pass=#{t.passed} fail=#{t.failed.size} error=#{t.errored.size}")
        t.failed.each { |f| log.call("  FAIL #{f[:method]}: #{f[:message]}") }
        t.errored.each { |e| log.call("  ERROR #{e[:method]}: #{e[:message]}") }
        total_pass += t.passed; total_fail += t.failed.size; total_err += t.errored.size
      end
      log.call("TOTAL: pass=#{total_pass} fail=#{total_fail} error=#{total_err}")
      total_fail + total_err
    end
  end
end
```

- [ ] **Step 2: Verify GREEN**

Wire the test page (Task 1.3) and run. Expected: `SmokeTest: pass=6 fail=0 error=0` and `TOTAL: pass=6 fail=0 error=0`.

- [ ] **Step 3: Commit GREEN**

```bash
git add web/test_kit/test_kit.rb
git commit -m "$(cat <<'EOF'
feat: implement TestKit minimal browser test framework

Picotest-API-compatible subset (assert/setup/teardown). Uses
inherited-hook subclass registry for portability across PicoRuby builds
that may lack picoruby-metaprog.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 1.3: Test runner page

**Files:**
- Create: `web/test/index.html`

The test runner page is a minimal HTML that loads PicoRuby:wasm + test_kit + test files and runs `TestKit::Runner.run`. We use the same wasm bootstrap as the main app but no AI/three.js.

- [ ] **Step 1: Create test runner HTML**

Create `web/test/index.html`:

```html
<!DOCTYPE html>
<html lang="ja">
<head>
  <meta charset="UTF-8">
  <title>TestKit — picoruby-wasm-ai-repl unit tests</title>
  <style>
    body { font-family: 'SF Mono', Menlo, monospace; background: #0d0d1a; color: #d0d0e0; padding: 20px; }
    #output { white-space: pre-wrap; }
    .pass { color: #6cd06c; }
    .fail { color: #ff8b6b; }
  </style>
</head>
<body>
<h1>TestKit Runner</h1>
<div id="output">Loading PicoRuby.wasm...</div>

<script type="module">
  // Bridge: aireplLog is reused for test output reporting.
  window.aireplLog = function(text) {
    const out = document.getElementById('output');
    const line = document.createElement('div');
    const s = String(text);
    line.textContent = s;
    if (s.startsWith('  FAIL') || s.startsWith('  ERROR') || s.startsWith('TOTAL') && s.includes('fail=') && !s.match(/fail=0\s/)) {
      line.className = 'fail';
    } else if (s.startsWith('TOTAL') && s.includes('fail=0') && s.includes('error=0')) {
      line.className = 'pass';
    }
    out.appendChild(line);
  };

  // Use the picoruby-wasm bundle from CDN (matches main app)
  const { default: PicoRuby } = await import('https://cdn.jsdelivr.net/npm/picoruby/dist/picoruby.js');
  const Module = await PicoRuby();
  window.picorubyModule = Module;
  document.getElementById('output').textContent = '';

  // Load all test_kit Ruby files into a single string and inject as task.
  // We wrap in `class Object; ...; end` because picorb_create_task inherits
  // target_class from the calling proc (NOT Object), which would land top-level
  // module/class definitions in a weird scope where `Object.const_defined?` lies.
  // Wrapping puts everything on Object's iv table, mimicking the main app's
  // user-task injection pattern.
  const files = ['../test_kit/test_kit.rb', '../test_kit/test_kit_test.rb', '../ruby/chrome_ai.rb', '../ruby/repl.rb'];
  const sources = await Promise.all(files.map(f => fetch(f).then(r => r.text())));
  const inner = sources.join("\n") + "\nTestKit::Runner.run\n";
  const program = "class Object\n" + inner + "\nend\n";
  Module.ccall('picorb_create_task', 'number', ['string'], [program]);
</script>
</body>
</html>
```

- [ ] **Step 2: Start dev server**

```bash
rake server
```
Expected: server listens on `http://localhost:8000/`.

- [ ] **Step 3: Open test page in browser**

Navigate to `http://localhost:8000/test/`. Expected: output area shows `SmokeTest: pass=6 fail=0 error=0` and `TOTAL: pass=6 fail=0 error=0`.

- [ ] **Step 4: Automate via chrome-devtools-mcp**

Use `mcp__plugin_chrome-devtools-mcp_chrome-devtools__navigate_page` to `http://localhost:8000/test/`, then `mcp__plugin_chrome-devtools-mcp_chrome-devtools__get_console_message` to read the page. Confirm output contains `pass=6 fail=0 error=0`.

- [ ] **Step 5: Commit**

```bash
git add web/test/index.html
git commit -m "$(cat <<'EOF'
feat: add TestKit runner page (web/test/) for browser unit tests

Loads picoruby.wasm from CDN, injects test_kit + test files via
picorb_create_task, reports results via aireplLog. Reachable at
/test/ during local rake server.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Phase 2: Refactor existing v0 into 5 layers (no new API yet)

**Strategy:** rebuild the layered files, then atomically replace `web/index.html` with a slim shell that loads them. Behavior must be identical to v0.

### Task 2.1: Extract L0 JS — three.js setup

**Files:**
- Create: `web/js/three-setup.js`

- [ ] **Step 1: Write three-setup.js**

Extract lines 55-117 of v0 `web/index.html` (`<script type="module">` block) up through the `aireplResetScene` definition. Specifically the scene/camera/renderer/lights/grid/animation loop + `aireplResetScene`/`aireplShader` window helpers.

```javascript
// L0: three.js scene initialization + animation loop + scene-reset helpers.
// Exposes: window.THREE, window.scene, window.camera, window.renderer,
//          window.animatedObjects, window.aireplResetScene, window.aireplShader
import * as THREE from 'three';
window.THREE = THREE;

const canvas = document.getElementById('three-canvas');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true });
renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));

const scene = new THREE.Scene();
scene.background = new THREE.Color(0x10101e);

const camera = new THREE.PerspectiveCamera(60, 1, 0.1, 1000);
camera.position.set(2.5, 2, 4);
camera.lookAt(0, 0, 0);

scene.add(new THREE.HemisphereLight(0xffffff, 0x202040, 1.0));
const dirLight = new THREE.DirectionalLight(0xffffff, 0.6);
dirLight.position.set(3, 4, 2);
scene.add(dirLight);

const grid = new THREE.GridHelper(10, 20, 0x444466, 0x222244);
grid.position.y = -1;
scene.add(grid);

const animatedObjects = [];
const clock = new THREE.Clock();

function resize() {
  const w = canvas.clientWidth, h = canvas.clientHeight;
  if (w === 0 || h === 0) return;
  renderer.setSize(w, h, false);
  camera.aspect = w / h;
  camera.updateProjectionMatrix();
}
new ResizeObserver(resize).observe(canvas);
resize();

function tick() {
  const t = clock.getElapsedTime();
  const dt = clock.getDelta();
  for (const obj of animatedObjects) {
    if (typeof obj.userData.tick === 'function') {
      try { obj.userData.tick(t, dt); } catch (e) { console.warn(e); }
    } else {
      obj.rotation.x = t * 0.4;
      obj.rotation.y = t * 0.6;
    }
    if (obj.material && obj.material.uniforms && obj.material.uniforms.time) {
      obj.material.uniforms.time.value = t;
    }
  }
  renderer.render(scene, camera);
  requestAnimationFrame(tick);
}
tick();

window.scene = scene;
window.camera = camera;
window.renderer = renderer;
window.animatedObjects = animatedObjects;

window.aireplResetScene = function() {
  while (animatedObjects.length) {
    const obj = animatedObjects.pop();
    scene.remove(obj);
    if (obj.geometry) obj.geometry.dispose();
    if (obj.material) {
      if (Array.isArray(obj.material)) obj.material.forEach(m => m.dispose());
      else obj.material.dispose();
    }
  }
};

window.aireplShader = function(vertB64, fragB64, uniformsRefOrNull) {
  const decode = (b) => atob(b);
  return new THREE.ShaderMaterial({
    vertexShader: decode(vertB64),
    fragmentShader: decode(fragB64),
    uniforms: uniformsRefOrNull || { time: { value: 0 } }
  });
};
```

- [ ] **Step 2: Commit (no behavior change yet — index.html still has originals)**

```bash
git add web/js/three-setup.js
git commit -m "$(cat <<'EOF'
refactor: extract three.js setup to web/js/three-setup.js (L0)

Pure copy of v0 code; index.html switches to load this in Task 2.5.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 2.2: Extract L0 JS — bridge

**Files:**
- Create: `web/js/bridge.js`

- [ ] **Step 1: Write bridge.js**

Extract `aireplInsert`, `aireplRunInMain`, `aireplLog`, `aireplLoadFile`, `aireplDownload`, `aireplObserveLines`, `aireplListClasses`, plus the session-log/defined-classes globals. (Lines 121-328 of v0 `web/index.html`, excluding the keydown listener and the three.js bits already extracted.)

```javascript
// L0: Bridge between PicoRuby (Ruby in wasm) and the DOM/file I/O.
// Workarounds picoruby-wasm's flawed JSON encoding for control chars by
// passing JS::Object refs and using window.* helpers.
//
// Exposes:
//   window.aireplInsert, aireplRunInMain, aireplLog, aireplLoadFile,
//   aireplDownload, aireplObserveLines, aireplListClasses
//   window._aireplSessionLog, window._aireplDefinedClasses,
//   window._aireplLastError

window._aireplSessionLog = [];
window._aireplDefinedClasses = new Set();
window._aireplLastError = null;

window.aireplInsert = function(ta, text) {
  const start = ta.selectionStart;
  const val = ta.value;
  ta.value = val.substring(0, start) + text + val.substring(start);
  ta.selectionStart = ta.selectionEnd = start + text.length;
};

window.aireplLog = function(text) {
  const out = document.getElementById('output');
  const entry = document.createElement('div');
  entry.className = 'entry info';
  const lbl = document.createElement('div');
  lbl.className = 'label';
  lbl.textContent = 'observe';
  const val = document.createElement('div');
  val.className = 'value';
  val.textContent = String(text);
  entry.appendChild(lbl);
  entry.appendChild(val);
  out.appendChild(entry);
  out.scrollTop = out.scrollHeight;
};

window.aireplRunInMain = function(textarea) {
  if (!window.picorubyModule || !window.picorubyModule.ccall) {
    console.error('[airepl] picorubyModule not ready');
    return -1;
  }
  window._aireplLastError = null;
  const cleaned = textarea.value
    .split('\n')
    .filter(line => !line.trim().match(/^```/))
    .join('\n');
  const wrapped =
    "class Object\n" +
    "  begin\n" +
    cleaned +
    "\n  rescue => __airepl_err\n" +
    "    JS.global[:_aireplLastError] = __airepl_err.class.to_s + ': ' + __airepl_err.message\n" +
    "  end\n" +
    "end\n";
  const taskId = window.picorubyModule.ccall(
    'picorb_create_task', 'number', ['string'], [wrapped]
  );
  if (taskId >= 0 && cleaned.trim().length > 0) {
    window._aireplSessionLog.push(cleaned);
    const matches = cleaned.matchAll(/^\s*(?:class|module)\s+([A-Z][A-Za-z0-9_]*)\b/gm);
    for (const m of matches) {
      window._aireplDefinedClasses.add(m[1]);
    }
  }
  return taskId;
};

window.aireplListClasses = function() {
  return Array.from(window._aireplDefinedClasses);
};

window.aireplObserveLines = function() {
  const log = window._aireplSessionLog;
  const result = {};
  const order = [];
  for (const code of log) {
    const lines = code.split('\n');
    let currentClass = null;
    for (const line of lines) {
      const cm = line.match(/^\s*(?:class|module)\s+([A-Z][A-Za-z0-9_]*)/);
      if (cm) {
        currentClass = cm[1];
        if (!result[currentClass]) {
          result[currentClass] = { cmethods: new Set(), imethods: new Set(), consts: new Set() };
          order.push(currentClass);
        }
        continue;
      }
      if (currentClass) {
        const sm = line.match(/^\s*def\s+self\.([a-z_][A-Za-z0-9_?!]*)/);
        if (sm) { result[currentClass].cmethods.add(sm[1]); continue; }
        const dm = line.match(/^\s*def\s+([a-z_][A-Za-z0-9_?!]*)/);
        if (dm) { result[currentClass].imethods.add(dm[1]); continue; }
        const km = line.match(/^\s*([A-Z][A-Z0-9_]*)\s*=/);
        if (km) { result[currentClass].consts.add(km[1]); }
      }
    }
  }
  const out = [];
  for (const name of order) {
    const cms = Array.from(result[name].cmethods);
    const ims = Array.from(result[name].imethods);
    const cns = Array.from(result[name].consts);
    const fmt = (a) => a.length ? '[' + a.join(', ') + ']' : '[]';
    out.push(name + '  cms=' + fmt(cms) + '  ims=' + fmt(ims) + '  consts=' + fmt(cns));
  }
  return out;
};

window.aireplLoadFile = async function(file) {
  const text = await file.text();
  const lines = text.split('\n');
  const runs = [];
  let buffer = [];
  for (const line of lines) {
    if (line.match(/^\s*#\s*=+\s*run\s+\d+\s*=+\s*$/i)) {
      if (buffer.length) runs.push(buffer.join('\n'));
      buffer = [];
    } else {
      buffer.push(line);
    }
  }
  if (buffer.length) runs.push(buffer.join('\n'));

  let queued = 0;
  for (const code of runs) {
    const meaningful = code.split('\n').some(l => {
      const t = l.trim();
      return t.length > 0 && !t.startsWith('#');
    });
    if (!meaningful) continue;
    const fakeTa = { value: code };
    const id = window.aireplRunInMain(fakeTa);
    if (id >= 0) queued++;
  }
  return queued;
};

window.aireplDownload = function() {
  const ts = new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19);
  const lines = window._aireplSessionLog;
  if (lines.length === 0) {
    alert('まだ実行履歴ないで。Cmd/Ctrl+Shift+Enter でなんか走らせてから。');
    return;
  }
  const header =
    "# picoruby-wasm-ai-repl session export\n" +
    "# generated: " + new Date().toString() + "\n" +
    "# replay: paste into the editor or load file with picoruby-shell\n\n";
  const body = lines.map((code, i) =>
    "# ============ run " + (i + 1) + " ============\n" + code
  ).join("\n\n");
  const content = header + body + "\n";
  const blob = new Blob([content], { type: 'text/x-ruby' });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = 'picoruby-session-' + ts + '.rb';
  document.body.appendChild(a);
  a.click();
  document.body.removeChild(a);
  setTimeout(() => URL.revokeObjectURL(url), 1000);
};
```

- [ ] **Step 2: Commit**

```bash
git add web/js/bridge.js
git commit -m "$(cat <<'EOF'
refactor: extract Ruby↔DOM bridge to web/js/bridge.js (L0)

Insert/run/log/load/download/observe helpers + session log + defined-class
tracker. Pure copy from v0 index.html.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 2.3: Extract L0 JS — keys

**Files:**
- Create: `web/js/keys.js`

- [ ] **Step 1: Write keys.js**

```javascript
// L0: Capture-phase keyboard handler. PicoRuby's keydown handler runs as a
// queued task (next RAF), so its event.preventDefault() lands too late to
// prevent native browser shortcuts (e.g., macOS context menu on Cmd+Enter).
// We catch Cmd/Ctrl+Shift+Enter here, synchronously, before Ruby's listener
// queues. The actual run logic remains in Ruby's keydown handler.

document.addEventListener('DOMContentLoaded', () => {
  const editor = document.getElementById('editor');
  if (!editor) return;
  editor.addEventListener('keydown', (e) => {
    if (e.key === 'Enter' && e.shiftKey && (e.metaKey || e.ctrlKey)) {
      e.preventDefault();
    }
  }, true);
});
```

- [ ] **Step 2: Commit**

```bash
git add web/js/keys.js
git commit -m "$(cat <<'EOF'
refactor: extract capture-phase key handler to web/js/keys.js (L0)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 2.4: Extract L0 JS — picoruby-loader

**Files:**
- Create: `web/js/picoruby-loader.js`

- [ ] **Step 1: Locate the loader code in v0 index.html**

The current `web/index.html` (around lines 550-629 — see actual file) contains a `<script type="module">` block that imports picoruby from CDN, awaits the module, sets `window.picorubyModule`, removes the preloader, and triggers Ruby script tag execution. Read those lines directly from the file when implementing.

- [ ] **Step 2: Write picoruby-loader.js**

```javascript
// L0: Load PicoRuby.wasm, expose window.picorubyModule, then load and inject
// all <script type="text/picoruby"> sources into the wasm VM as one task.
// Removes the preloader on success.

import('https://cdn.jsdelivr.net/npm/picoruby/dist/picoruby.js').then(async (mod) => {
  const PicoRuby = mod.default;
  const Module = await PicoRuby();
  window.picorubyModule = Module;

  // Collect all <script type="text/picoruby" src="..."> tags in document
  // order. We use this custom MIME to keep PicoRuby:wasm's own boot from
  // attempting to execute them; we do the inject ourselves below.
  const tags = Array.from(document.querySelectorAll('script[type="text/picoruby"]'));
  const sources = [];
  for (const t of tags) {
    if (t.src) {
      const r = await fetch(t.src);
      sources.push(await r.text());
    } else {
      sources.push(t.textContent || '');
    }
  }
  // Wrap in `class Object` for the same reason as the test runner:
  // picorb_create_task tasks inherit target_class from the calling proc,
  // so without the wrap our top-level `module Repl` etc. would land on
  // Module class instead of Object. Wrapping puts L1-L4 on Object,
  // matching what user-driven runs see (aireplRunInMain also wraps).
  const inner = sources.join("\n");
  if (inner.trim().length > 0) {
    const program = "class Object\n" + inner + "\nend\n";
    Module.ccall('picorb_create_task', 'number', ['string'], [program]);
  }

  document.getElementById('preloader').classList.add('hidden');
  const status = document.getElementById('status');
  if (status) {
    status.textContent = 'ready';
    status.className = 'ready';
  }
}).catch(err => {
  console.error('[airepl] PicoRuby load failed:', err);
  const pre = document.getElementById('preloader');
  if (pre) pre.querySelector('.msg').textContent = 'PicoRuby ロード失敗: ' + err.message;
});
```

(Note: the v1 design uses MIME `text/picoruby` for our managed Ruby tags so picoruby-wasm's own auto-loader does not double-fire. Verify against current picoruby-wasm bootstrap behavior — if it auto-runs `text/ruby` tags we need this distinction; if not, we can keep `text/ruby`. Confirm during execution and adjust if needed.)

- [ ] **Step 3: Commit**

```bash
git add web/js/picoruby-loader.js
git commit -m "$(cat <<'EOF'
refactor: extract PicoRuby.wasm loader to web/js/picoruby-loader.js (L0)

Loads wasm, fetches all script[type=text/picoruby] sources, injects as a
single picorb_create_task. Removes preloader on success.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 2.5: Extract L1 ChromeAI — LanguageModel — RED

The existing `AIRepl` module owns all LanguageModel interaction. L1 carves out the binding (creation, prompt, prompt_streaming) to `ChromeAI::LanguageModel`. L3 (`AIFlow`) keeps the system-prompt pipeline.

**Files:**
- Create: `web/test_kit/chrome_ai_test.rb`

- [ ] **Step 1: Write the failing spec**

Because actual JS API calls require a browser, this test only exercises Ruby-level shape: class exists, has the expected methods.

```ruby
class ChromeAILanguageModelTest < TestKit::Test
  def test_class_is_defined
    assert(defined?(ChromeAI::LanguageModel))
  end

  def test_class_responds_to_create
    assert(ChromeAI::LanguageModel.respond_to?(:create))
  end

  def test_session_responds_to_prompt
    # We can't actually call .create without browser API, but we can check
    # that the interface contract is documented via INSTANCE_METHODS.
    expected = [:prompt, :prompt_streaming, :destroy]
    expected.each do |m|
      assert(
        ChromeAI::LanguageModel::Session.instance_methods.include?(m),
        "Session should define ##{m}"
      )
    end
  end
end
```

(Note: PicoRuby's `defined?` may be flaky — replace with `assert(ChromeAI.const_defined?(:LanguageModel))`.)

Final file:

```ruby
class ChromeAILanguageModelTest < TestKit::Test
  def test_module_is_defined
    assert(Object.const_defined?(:ChromeAI))
    assert(ChromeAI.const_defined?(:LanguageModel))
  end

  def test_class_responds_to_create
    assert(ChromeAI::LanguageModel.respond_to?(:create))
  end

  def test_session_class_exists
    assert(ChromeAI::LanguageModel.const_defined?(:Session))
    expected = [:prompt, :prompt_streaming, :destroy]
    actual = ChromeAI::LanguageModel::Session.instance_methods
    expected.each do |m|
      assert(actual.include?(m), "Session should define ##{m}, got: #{actual.inspect}")
    end
  end
end
```

- [ ] **Step 2: Verify RED**

Reload `/test/`. Expected: 3 failures (`ChromeAI` undefined). Use chrome-devtools-mcp to verify if executing autonomously.

- [ ] **Step 3: Commit RED**

```bash
git add web/test_kit/chrome_ai_test.rb
git commit -m "$(cat <<'EOF'
test: add failing spec for ChromeAI::LanguageModel structure

Verifies module/class/method shape. Implementation in Task 2.6.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 2.6: Extract L1 ChromeAI — LanguageModel — GREEN

**Files:**
- Create: `web/ruby/chrome_ai.rb`

- [ ] **Step 1: Implement ChromeAI::LanguageModel**

```ruby
# L1: Chrome built-in AI bindings. The only Ruby layer that touches
# JS.global[:LanguageModel] etc. directly.
#
# Design: each API gets a Session-like object. .await is hidden behind
# Ruby-style synchronous methods. Streaming is exposed as a block API.

module ChromeAI
  module_function

  def to_js_options(hash)
    return nil if hash.nil?
    JS::Bridge.to_js(hash)
  end

  class LanguageModel
    def self.create(options = nil)
      js_session = JS.global[:LanguageModel].create(*[ChromeAI.to_js_options(options)].compact).await
      Session.new(js_session)
    end

    class Session
      def initialize(js_session)
        @js = js_session
      end

      def prompt(text)
        @js.prompt(text.to_s).await.to_s
      end

      def prompt_streaming(text)
        reader = @js.promptStreaming(text.to_s).getReader
        loop do
          chunk = reader.read.await
          break if chunk[:done] == true
          value = chunk[:value]
          yield value if block_given?
        end
        nil
      end

      def destroy
        @js.destroy if @js.respond_to?(:destroy)
        @js = nil
      end
    end
  end
end
```

- [ ] **Step 2: Wire into test runner**

Update `web/test/index.html`'s `files` array to include `'../ruby/chrome_ai.rb'` before `'../test_kit/chrome_ai_test.rb'`. Reload.

Expected: `ChromeAILanguageModelTest: pass=3 fail=0 error=0`.

- [ ] **Step 3: Commit GREEN**

```bash
git add web/ruby/chrome_ai.rb web/test/index.html
git commit -m "$(cat <<'EOF'
feat: implement ChromeAI::LanguageModel (L1 binding)

Wraps JS.global[:LanguageModel] with Ruby-style sync API:
.create returns Session; #prompt is sync, #prompt_streaming yields chunks.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 2.7: Extract L2 REPL Framework — RED

**Files:**
- Create: `web/test_kit/repl_test.rb`

L2 contains: `Repl::Editor` (DOM editor I/O), `Repl::Runner` (run from editor / from string), `Repl::Output` (output panel writes), `Repl::Persistence` (parse & format `.rb` session files), `Repl::Observer` (introspection).

Pure-Ruby testable parts: `Repl::Persistence` parser/formatter (file format only), `Repl::Output` formatting helpers.

- [ ] **Step 1: Write failing tests for Persistence parser/formatter**

```ruby
class ReplPersistenceTest < TestKit::Test
  def test_format_creates_run_separators
    runs = ["Lib.cube(0xff0000)", "Lib.sphere(0x00ff00)"]
    out = Repl::Persistence.format(runs)
    assert(out.include?("# ============ run 1 ============"))
    assert(out.include?("# ============ run 2 ============"))
    assert(out.include?("Lib.cube(0xff0000)"))
    assert(out.include?("Lib.sphere(0x00ff00)"))
  end

  def test_parse_splits_runs_by_separator
    text = "# ============ run 1 ============\nLib.cube(1)\n\n# ============ run 2 ============\nLib.cube(2)\n"
    runs = Repl::Persistence.parse(text)
    assert_equal(2, runs.length)
    assert(runs[0].include?("Lib.cube(1)"))
    assert(runs[1].include?("Lib.cube(2)"))
  end

  def test_parse_skips_pure_comment_chunks
    text = "# header line\n# only comments\n"
    runs = Repl::Persistence.parse(text)
    assert_equal(0, runs.length)
  end

  def test_parse_keeps_non_comment_lines
    text = "Lib.cube(1)\n# trailing comment\nLib.sphere(2)\n"
    runs = Repl::Persistence.parse(text)
    assert_equal(1, runs.length)
    assert(runs[0].include?("Lib.cube(1)"))
    assert(runs[0].include?("Lib.sphere(2)"))
  end
end
```

- [ ] **Step 2: Verify RED**

Reload `/test/`. Expected: 4 failures with `Repl::Persistence` undefined.

- [ ] **Step 3: Commit RED**

```bash
git add web/test_kit/repl_test.rb
git commit -m "$(cat <<'EOF'
test: add failing spec for Repl::Persistence parse/format

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 2.8: Extract L2 REPL Framework — GREEN

**Files:**
- Create: `web/ruby/repl.rb`

- [ ] **Step 1: Implement Repl module**

```ruby
# L2: REPL framework. Owns editor I/O, run mechanism, output panel,
# session save/load, and observation. MUST NOT import L1 (ChromeAI) or
# L3 (AIFlow). AI features are composed at L3.

module Repl
  module Editor
    module_function

    def textarea
      JS.global[:document].getElementById("editor")
    end

    def value
      textarea[:value].to_s
    end

    def value=(s)
      textarea[:value] = s
    end

    def insert_at_cursor(text)
      JS.global.aireplInsert(textarea, text)
    end
  end

  module Runner
    module_function

    def run_current
      JS.global.aireplRunInMain(Editor.textarea)
    end

    def run_string(s)
      fake = { value: s }
      JS.global.aireplRunInMain(JS::Bridge.to_js(fake))
    end
  end

  module Output
    module_function

    def log(text)
      JS.global.aireplLog(text.to_s)
    end
  end

  module Persistence
    module_function

    SEPARATOR_PREFIX = "# ============ run "

    def format(runs)
      header = "# picoruby-wasm-ai-repl session export\n# replay: paste into the editor or load file with picoruby-shell\n\n"
      body = runs.each_with_index.map { |code, i|
        "#{SEPARATOR_PREFIX}#{i + 1} ============\n#{code}"
      }.join("\n\n")
      header + body + "\n"
    end

    def parse(text)
      runs = []
      buffer = []
      text.split("\n").each do |line|
        stripped = line.strip
        if stripped.start_with?(SEPARATOR_PREFIX) || (stripped.start_with?("# =") && stripped.include?("run "))
          runs << buffer.join("\n") if buffer.any?
          buffer = []
        else
          buffer << line
        end
      end
      runs << buffer.join("\n") if buffer.any?
      runs.reject! do |code|
        code.split("\n").none? { |l| t = l.strip; t.length > 0 && !t.start_with?("#") }
      end
      runs
    end

    def download
      JS.global.aireplDownload
    end
  end

  module Observer
    module_function

    def observe
      Output.log("=== Repl::Observer.observe ===")
      lines = JS.global.aireplObserveLines.to_a
      if lines.empty?
        Output.log("(まだ class が定着してへん)")
        return 0
      end
      lines.each { |l| Output.log(l.to_s) }
      lines.length
    end
  end
end
```

- [ ] **Step 2: Wire into test runner**

Update `web/test/index.html` to load `'../ruby/repl.rb'` before `repl_test.rb`. Reload.

Expected: `ReplPersistenceTest: pass=4 fail=0 error=0`.

- [ ] **Step 3: Commit GREEN**

```bash
git add web/ruby/repl.rb web/test/index.html
git commit -m "$(cat <<'EOF'
feat: implement Repl module (L2 REPL framework)

Editor / Runner / Output / Persistence / Observer submodules.
Persistence parse/format covered by unit tests; the rest are thin
DOM bridges verified later by smoke scripts.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 2.9: Extract L3 AI Flow

**Files:**
- Create: `web/ruby/ai_flow.rb`

L3 owns the system prompt and the comment→completion pipeline. v1 keeps it LanguageModel-only (no Translator/Summarizer integration yet).

- [ ] **Step 1: Implement AIFlow module**

```ruby
# L3: AI-driven completion flow. Composes L1 (ChromeAI::LanguageModel) and
# L2 (Repl::Editor / Repl::Output). v1 uses LanguageModel only.

module AIFlow
  SYSTEM_PROMPT = <<~PROMPT.freeze
    You write PicoRuby (mruby) code for three.js. Output ONLY Ruby. No markdown, no prose.
    The VM is PERSISTENT: classes, methods, and constants you define survive across runs.
    Each Run is wrapped in `class Object; ...; end` so top-level constructs land on Object.
    JS interop:
      JS.global[:THREE]              # three.js namespace
      JS.global[:scene]              # active scene
      JS.global[:animatedObjects]    # array; pushed objects auto-rotate
      JS.global.aireplResetScene     # remove all user-added objects
    Recommended pattern (defines a reusable class on Object):
      class Lib
        T = JS.global[:THREE]
        S = JS.global[:scene]
        A = JS.global[:animatedObjects]
        def self.cube(color)
          g = T[:BoxGeometry].new(1,1,1)
          m = T[:MeshStandardMaterial].new(JS::Bridge.to_js({color: color}))
          mesh = T[:Mesh].new(g, m); S.add(mesh); A.push(mesh); mesh
        end
      end
    Then later runs can do: Lib.cube(0xff3333)
    Color values: integer hex literals like 0xff3333. Never parse color strings.
    Identifiers: ASCII only. Never use Japanese identifiers.
    Forbidden methods: defined?, Hash#fetch, String#reverse, String#rjust, inline rescue, proc, lambda, Math::PI.
    String#gsub takes only a String pattern (no Regexp) — chain string gsubs.
  PROMPT

  @session = nil

  module_function

  def ensure_session
    @session ||= ChromeAI::LanguageModel.create(systemPrompt: SYSTEM_PROMPT)
  end

  def reset_session
    @session&.destroy
    @session = nil
  end

  def complete_then_run
    code = Repl::Editor.value
    has_comment = code.lines.any? { |l| l.strip.start_with?("#") }
    if has_comment
      stream_completion_into_editor(code)
    end
    Repl::Runner.run_current
  end

  def stream_completion_into_editor(prompt_text)
    ensure_session.prompt_streaming(prompt_text) do |chunk|
      Repl::Editor.insert_at_cursor(chunk.to_s)
    end
  end
end
```

- [ ] **Step 2: Commit (no test — covered by integration smoke later)**

```bash
git add web/ruby/ai_flow.rb
git commit -m "$(cat <<'EOF'
feat: implement AIFlow module (L3) using ChromeAI::LanguageModel

System prompt + complete-then-run pipeline. Behavior preserved from v0.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 2.10: Extract L4 Playground

**Files:**
- Create: `web/ruby/playground.rb`

- [ ] **Step 1: Implement Playground module with default Lib helper**

```ruby
# L4: Playground content. v1 ships the three.js Lib helper as a starting
# point. Users can redefine Lib at runtime; this is just the boot default.

module Playground
  module ThreeDefaults
    def self.install
      script = <<~RUBY
        class Lib
          T = JS.global[:THREE]
          S = JS.global[:scene]
          A = JS.global[:animatedObjects]
          def self.cube(color)
            g = T[:BoxGeometry].new(1, 1, 1)
            m = T[:MeshStandardMaterial].new(JS::Bridge.to_js({color: color}))
            mesh = T[:Mesh].new(g, m); S.add(mesh); A.push(mesh); mesh
          end
          def self.sphere(color)
            g = T[:SphereGeometry].new(0.7, 16, 16)
            m = T[:MeshStandardMaterial].new(JS::Bridge.to_js({color: color}))
            mesh = T[:Mesh].new(g, m); S.add(mesh); A.push(mesh); mesh
          end
        end
      RUBY
      Repl::Runner.run_string(script)
    end
  end
end
```

- [ ] **Step 2: Commit**

```bash
git add web/ruby/playground.rb
git commit -m "$(cat <<'EOF'
feat: implement Playground (L4) with three.js Lib defaults

Playground::ThreeDefaults.install loads the default Lib class with
cube/sphere helpers via Repl::Runner.run_string.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 2.11: boot.rb — entrypoint wiring

**Files:**
- Create: `web/ruby/boot.rb`

- [ ] **Step 1: Implement boot.rb**

```ruby
# Entry point. Wires up button handlers and key bindings, then installs
# Playground defaults so the user can immediately use Lib.cube etc.

require 'js'

# DOM event handlers
document = JS.global[:document]

document.getElementById("btn-observe")[:onclick] = ->(_e) { Repl::Observer.observe }
document.getElementById("btn-load")[:onclick] = ->(_e) { document.getElementById("file-input").click }
document.getElementById("btn-download")[:onclick] = ->(_e) { Repl::Persistence.download }
document.getElementById("btn-reset")[:onclick] = ->(_e) {
  JS.global.aireplResetScene
  document.getElementById("output")[:innerHTML] = ""
}

document.getElementById("file-input")[:onchange] = ->(e) {
  files = e[:target][:files]
  if files[:length].to_i > 0
    JS.global.aireplLoadFile(files[0]).await
  end
}

# Cmd/Ctrl+Shift+Enter run-or-complete
document.getElementById("editor")[:onkeydown] = ->(e) {
  key = e[:key].to_s
  shift = e[:shiftKey] == true
  meta_or_ctrl = (e[:metaKey] == true) || (e[:ctrlKey] == true)
  if key == "Enter" && shift && meta_or_ctrl
    e.preventDefault
    AIFlow.complete_then_run
  elsif key == "Escape"
    AIFlow.reset_session
  end
}

# Playground defaults
Playground::ThreeDefaults.install
```

- [ ] **Step 2: Commit**

```bash
git add web/ruby/boot.rb
git commit -m "$(cat <<'EOF'
feat: add boot.rb wiring DOM handlers and playground defaults

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 2.12: index.html — slim shell

**Files:**
- Modify: `web/index.html` (full rewrite)

- [ ] **Step 1: Replace index.html with shell**

Overwrite `web/index.html`:

```html
<!DOCTYPE html>
<html lang="ja">
<head>
  <meta charset="UTF-8">
  <title>picoruby-wasm-ai-repl — AI generates Ruby, PicoRuby drives three.js</title>
  <link rel="stylesheet" href="style.css">
  <script type="importmap">
  {
    "imports": {
      "three": "https://cdn.jsdelivr.net/npm/three@0.166.1/build/three.module.js"
    }
  }
  </script>
</head>
<body>

<div id="preloader">
  <div class="msg">PicoRuby.wasm をロード中…</div>
  <div class="sub">three.js + Chrome 組み込み AI を初期化しています</div>
</div>

<div id="header">
  <h1>picoruby-wasm-ai-repl × three.js</h1>
  <div class="spacer"></div>
  <div class="help">
    <kbd>Cmd/Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>Enter</kbd> Run
    <kbd>Esc</kbd> Reset AI session
  </div>
  <button id="btn-observe" type="button">Observe</button>
  <button id="btn-load" type="button">Load .rb</button>
  <input id="file-input" type="file" accept=".rb,text/x-ruby" style="display:none">
  <button id="btn-download" type="button">Download .rb</button>
  <button id="btn-reset" type="button">Reset Scene</button>
  <div id="status">起動中…</div>
</div>

<div id="main">
  <div id="editor-pane">
    <div class="pane-label">Editor — comments drive the AI, code drives PicoRuby + three.js</div>
    <textarea id="editor" spellcheck="false" autocomplete="off" autocapitalize="off"># class Lib に def self.cube(color) を生やす: 引数の色で立方体を追加して mesh 返す
</textarea>
  </div>
  <div id="canvas-pane">
    <div class="pane-label">Scene — three.js renders here, AI-generated Ruby manipulates it</div>
    <canvas id="three-canvas"></canvas>
    <div id="output"></div>
  </div>
</div>

<!-- L0: JS layer -->
<script type="module" src="js/three-setup.js"></script>
<script src="js/bridge.js"></script>
<script src="js/keys.js"></script>

<!-- L1-L4: Ruby layer (loaded as a single task by picoruby-loader) -->
<script type="text/picoruby" src="ruby/chrome_ai.rb"></script>
<script type="text/picoruby" src="ruby/repl.rb"></script>
<script type="text/picoruby" src="ruby/ai_flow.rb"></script>
<script type="text/picoruby" src="ruby/playground.rb"></script>
<script type="text/picoruby" src="ruby/boot.rb"></script>

<script type="module" src="js/picoruby-loader.js"></script>
</body>
</html>
```

- [ ] **Step 2: Manual smoke — full v0 behavior preserved**

Browser at `http://localhost:8000/`:
- Type `Lib.cube(0xff3333)` and Cmd+Shift+Enter — red cube appears
- Type `# rotating yellow cube` and Cmd+Shift+Enter — AI streams code, then yellow cube appears
- Click Observe — output lists `Lib  cms=[cube, sphere]  ims=[]  consts=[T, S, A]`
- Click Download .rb — file downloads
- Click Load .rb on the downloaded file — runs replay
- Click Reset Scene — scene clears

- [ ] **Step 3: Automate via chrome-devtools-mcp**

Navigate, inject text via `mcp__plugin_chrome-devtools-mcp_chrome-devtools__evaluate_script` to set `editor.value`, dispatch keydown, observe canvas via screenshot.

- [ ] **Step 4: Commit**

```bash
git add web/index.html
git commit -m "$(cat <<'EOF'
refactor: slim index.html to layered shell loading js/ + ruby/

All inline JS/Ruby moved to web/js/* and web/ruby/* per v1 design.
Behavior preserved from v0 (verified via manual + chrome-devtools-mcp).

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 2.13: Verify L2 independence (no L1 import)

This is a structural check, not a runtime test, but enforced as a habit.

- [ ] **Step 1: grep for AI references in repl.rb**

```bash
grep -E "ChromeAI|LanguageModel|AIFlow" web/ruby/repl.rb
```
Expected: no output. (If any match, refactor to remove the dependency.)

- [ ] **Step 2: Note in boundary-notes.md**

Append to `docs/boundary-notes.md` under "v1 実装中の発見":

```markdown
### 2026-05-04 — L2 (Repl) achieves L1 independence — design-validated
`grep ChromeAI|LanguageModel|AIFlow web/ruby/repl.rb` empty. Repl module
operates entirely on DOM + JS bridge calls, no AI awareness. This validates
the layered architecture's first cut and is the first signal that L1
could later cleanly become a separate mrbgem with no L2 entanglement.
```

- [ ] **Step 3: Commit**

```bash
git add docs/boundary-notes.md
git commit -m "$(cat <<'EOF'
docs: record L2 independence verification in boundary-notes

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Phase 3: Add ChromeAI::Translator

### Task 3.1: Translator unit shape — RED

**Files:**
- Modify: `web/test_kit/chrome_ai_test.rb`

- [ ] **Step 1: Append failing tests**

Add to `web/test_kit/chrome_ai_test.rb`:

```ruby
class ChromeAITranslatorTest < TestKit::Test
  def test_class_is_defined
    assert(ChromeAI.const_defined?(:Translator))
  end

  def test_class_responds_to_create
    assert(ChromeAI::Translator.respond_to?(:create))
  end

  def test_session_translates_method_exists
    assert(ChromeAI::Translator::Session.instance_methods.include?(:translate))
  end
end
```

- [ ] **Step 2: Verify RED**

`/test/`. Expected: 3 new failures.

- [ ] **Step 3: Commit RED**

```bash
git add web/test_kit/chrome_ai_test.rb
git commit -m "$(cat <<'EOF'
test: add failing spec for ChromeAI::Translator structure

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 3.2: Translator implementation — GREEN

**Files:**
- Modify: `web/ruby/chrome_ai.rb`

- [ ] **Step 1: Append Translator class**

Append to `web/ruby/chrome_ai.rb` (inside `module ChromeAI`):

```ruby
  class Translator
    # options: { sourceLanguage: "ja", targetLanguage: "en" }
    def self.create(options)
      js_session = JS.global[:Translator].create(ChromeAI.to_js_options(options)).await
      Session.new(js_session)
    end

    class Session
      def initialize(js_session)
        @js = js_session
      end

      def translate(text)
        @js.translate(text.to_s).await.to_s
      end

      def destroy
        @js.destroy if @js.respond_to?(:destroy)
        @js = nil
      end
    end
  end
```

- [ ] **Step 2: Verify GREEN**

`/test/`. Expected: 3 new passes.

- [ ] **Step 3: Commit GREEN**

```bash
git add web/ruby/chrome_ai.rb
git commit -m "$(cat <<'EOF'
feat: implement ChromeAI::Translator binding

Wraps JS.global[:Translator] with .create returning Session#translate.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 3.3: Translator smoke script — RED → GREEN

**Files:**
- Create: `web/smoke/02-translator.rb`

- [ ] **Step 1: Write the smoke script**

```ruby
# Smoke 02: ChromeAI::Translator round-trip
# Expected output (visual check via Repl::Output):
#   smoke 02: ja->en "こんにちは" -> "Hello" (or similar English)
#   smoke 02: PASS

t = ChromeAI::Translator.create(sourceLanguage: "ja", targetLanguage: "en")
result = t.translate("こんにちは")
Repl::Output.log("smoke 02: ja->en \"こんにちは\" -> \"#{result}\"")
if result.length > 0 && result != "こんにちは"
  Repl::Output.log("smoke 02: PASS")
else
  Repl::Output.log("smoke 02: FAIL (got #{result.inspect})")
end
t.destroy
```

- [ ] **Step 2: Run via Load .rb in browser**

Open `/`. Click "Load .rb", select `web/smoke/02-translator.rb`. Expected output panel shows `smoke 02: ja->en ... PASS`.

- [ ] **Step 3: Automate via chrome-devtools-mcp**

```
mcp__plugin_chrome-devtools-mcp_chrome-devtools__navigate_page http://localhost:8000/
mcp__plugin_chrome-devtools-mcp_chrome-devtools__upload_file web/smoke/02-translator.rb #file-input
# Wait for output, then:
mcp__plugin_chrome-devtools-mcp_chrome-devtools__evaluate_script "document.getElementById('output').textContent"
# Assert it contains "smoke 02: PASS"
```

- [ ] **Step 4: Commit**

```bash
git add web/smoke/02-translator.rb
git commit -m "$(cat <<'EOF'
test: add Translator smoke script (ja -> en round-trip)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Phase 4: Add ChromeAI::Summarizer

### Task 4.1: Summarizer unit shape — RED

**Files:**
- Modify: `web/test_kit/chrome_ai_test.rb`

- [ ] **Step 1: Append failing tests**

```ruby
class ChromeAISummarizerTest < TestKit::Test
  def test_class_is_defined
    assert(ChromeAI.const_defined?(:Summarizer))
  end

  def test_class_responds_to_create
    assert(ChromeAI::Summarizer.respond_to?(:create))
  end

  def test_session_summarize_method_exists
    assert(ChromeAI::Summarizer::Session.instance_methods.include?(:summarize))
  end
end
```

- [ ] **Step 2: Verify RED — Step 3: Commit RED**

```bash
git add web/test_kit/chrome_ai_test.rb
git commit -m "$(cat <<'EOF'
test: add failing spec for ChromeAI::Summarizer structure

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 4.2: Summarizer implementation — GREEN

**Files:**
- Modify: `web/ruby/chrome_ai.rb`

- [ ] **Step 1: Append Summarizer class**

```ruby
  class Summarizer
    # options: { type: "key-points" | "tl;dr" | "headline" | "teaser",
    #            format: "plain-text" | "markdown",
    #            length: "short" | "medium" | "long" }
    def self.create(options = nil)
      js_session = JS.global[:Summarizer].create(*[ChromeAI.to_js_options(options)].compact).await
      Session.new(js_session)
    end

    class Session
      def initialize(js_session)
        @js = js_session
      end

      def summarize(text, options = nil)
        if options
          @js.summarize(text.to_s, ChromeAI.to_js_options(options)).await.to_s
        else
          @js.summarize(text.to_s).await.to_s
        end
      end

      def destroy
        @js.destroy if @js.respond_to?(:destroy)
        @js = nil
      end
    end
  end
```

- [ ] **Step 2: Verify GREEN — Step 3: Commit**

```bash
git add web/ruby/chrome_ai.rb
git commit -m "$(cat <<'EOF'
feat: implement ChromeAI::Summarizer binding

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 4.3: Summarizer smoke script

**Files:**
- Create: `web/smoke/03-summarizer.rb`

- [ ] **Step 1: Write smoke**

```ruby
# Smoke 03: ChromeAI::Summarizer
# Expected: a summary string of nonzero length, different from input.

source = "Ruby is a dynamic, interpreted, reflective, object-oriented, general-purpose programming language. " \
         "It was designed in the mid-1990s by Yukihiro Matsumoto. Ruby is known for its expressive syntax. " \
         "PicoRuby is a compact implementation targeting microcontrollers and WebAssembly."
s = ChromeAI::Summarizer.create(type: "key-points", length: "short")
result = s.summarize(source)
Repl::Output.log("smoke 03: source len=#{source.length}, summary len=#{result.length}")
Repl::Output.log("smoke 03: summary -> #{result}")
if result.length > 0 && result != source
  Repl::Output.log("smoke 03: PASS")
else
  Repl::Output.log("smoke 03: FAIL")
end
s.destroy
```

- [ ] **Step 2: Verify via Load .rb + chrome-devtools-mcp**

- [ ] **Step 3: Commit**

```bash
git add web/smoke/03-summarizer.rb
git commit -m "$(cat <<'EOF'
test: add Summarizer smoke script

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 4.4: REFACTOR — extract common ChromeAI session pattern (rule of 3)

After 3 implementations, look for duplication. Each `Session` class has identical `destroy` and `initialize`. Each top-level class has near-identical `create`.

**Files:**
- Modify: `web/ruby/chrome_ai.rb`

- [ ] **Step 1: Decide if extraction is justified**

Read the three classes side by side. Common pattern:
- `initialize(js_session)` storing `@js`
- `destroy` releasing `@js`

The `create` methods differ enough (option presence, await timing) to leave alone. Extract a small `BaseSession` for just `initialize` + `destroy`.

- [ ] **Step 2: Add BaseSession and update three Session classes to inherit**

```ruby
module ChromeAI
  class BaseSession
    def initialize(js_session)
      @js = js_session
    end

    def destroy
      @js.destroy if @js && @js.respond_to?(:destroy)
      @js = nil
    end
  end

  class LanguageModel
    class Session < BaseSession
      def prompt(text)
        @js.prompt(text.to_s).await.to_s
      end

      def prompt_streaming(text)
        reader = @js.promptStreaming(text.to_s).getReader
        loop do
          chunk = reader.read.await
          break if chunk[:done] == true
          yield chunk[:value] if block_given?
        end
        nil
      end
    end
    # ... .create unchanged
  end

  class Translator
    class Session < BaseSession
      def translate(text)
        @js.translate(text.to_s).await.to_s
      end
    end
  end

  class Summarizer
    class Session < BaseSession
      def summarize(text, options = nil)
        if options
          @js.summarize(text.to_s, ChromeAI.to_js_options(options)).await.to_s
        else
          @js.summarize(text.to_s).await.to_s
        end
      end
    end
  end
end
```

- [ ] **Step 3: Run all tests + smoke, verify no regression**

`/test/`: all passes. Run smokes 02 and 03 in `/`: both PASS.

- [ ] **Step 4: Note in boundary-notes.md**

```markdown
### 2026-05-04 — Rule of 3 — BaseSession extracted at v1.4
After implementing LanguageModel/Translator/Summarizer Session classes,
extracted ChromeAI::BaseSession for the common @js storage + destroy.
The .create class methods stayed separate (each has API-specific
option handling). This is the first reusable ChromeAI infrastructure
candidate — relevant when carving the future mrbgem.
```

- [ ] **Step 5: Commit REFACTOR**

```bash
git add web/ruby/chrome_ai.rb docs/boundary-notes.md
git commit -m "$(cat <<'EOF'
refactor: extract ChromeAI::BaseSession common to all 3 bindings

After the rule of 3 (LanguageModel/Translator/Summarizer all implemented
the same initialize/destroy), promoted the shared shape to a small base
class. .create class methods stay separate due to API-specific options.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Phase 5: Smoke completion + integration verification

### Task 5.1: Smoke 01 — LanguageModel

**Files:**
- Create: `web/smoke/01-language-model.rb`

- [ ] **Step 1: Write smoke**

```ruby
# Smoke 01: ChromeAI::LanguageModel basic + streaming
# Expected: non-empty replies; streaming yields >=1 chunk.

s = ChromeAI::LanguageModel.create
result = s.prompt("Reply with the single word: PASS")
Repl::Output.log("smoke 01a: prompt -> #{result.inspect}")
if result.upcase.include?("PASS")
  Repl::Output.log("smoke 01a: PASS")
else
  Repl::Output.log("smoke 01a: FAIL")
end

chunks = 0
s.prompt_streaming("Count: 1, 2, 3.") { |_c| chunks += 1 }
Repl::Output.log("smoke 01b: chunks=#{chunks}")
if chunks > 0
  Repl::Output.log("smoke 01b: PASS")
else
  Repl::Output.log("smoke 01b: FAIL")
end
s.destroy
```

- [ ] **Step 2: Run + chrome-devtools-mcp verify — Step 3: Commit**

```bash
git add web/smoke/01-language-model.rb
git commit -m "$(cat <<'EOF'
test: add LanguageModel smoke (sync prompt + streaming)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 5.2: Smoke 04 — three.js demo

**Files:**
- Create: `web/smoke/04-three-demo.rb`

- [ ] **Step 1: Write smoke**

```ruby
# Smoke 04: Playground three.js — verifies cube and sphere creation.
# Visual check: red cube + blue sphere appear in scene.

before = JS.global[:animatedObjects][:length].to_i
Lib.cube(0xff0000)
Lib.sphere(0x0066ff)
after = JS.global[:animatedObjects][:length].to_i
Repl::Output.log("smoke 04: animatedObjects #{before} -> #{after}")
if after - before == 2
  Repl::Output.log("smoke 04: PASS")
else
  Repl::Output.log("smoke 04: FAIL")
end
```

- [ ] **Step 2: Verify visually + via chrome-devtools-mcp screenshot — Step 3: Commit**

```bash
git add web/smoke/04-three-demo.rb
git commit -m "$(cat <<'EOF'
test: add three.js demo smoke (Lib.cube/sphere visual check)

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 5.3: Smoke 05 — save/load round-trip

**Files:**
- Create: `web/smoke/05-save-load.rb`

- [ ] **Step 1: Write smoke**

This smoke specifically tests `Repl::Persistence.parse` / `format` symmetry. Already partly covered by unit tests; this verifies end-to-end with JS bridge.

```ruby
# Smoke 05: Persistence format/parse symmetry
# Expected: round-trip preserves run boundaries.

original_runs = ["Lib.cube(0x111111)", "Lib.sphere(0x222222)\nLib.cube(0x333333)"]
text = Repl::Persistence.format(original_runs)
parsed = Repl::Persistence.parse(text)
Repl::Output.log("smoke 05: input #{original_runs.length} runs, parsed #{parsed.length} runs")
ok = parsed.length == original_runs.length &&
     parsed[0].include?("Lib.cube(0x111111)") &&
     parsed[1].include?("Lib.sphere(0x222222)") &&
     parsed[1].include?("Lib.cube(0x333333)")
Repl::Output.log(ok ? "smoke 05: PASS" : "smoke 05: FAIL")
```

- [ ] **Step 2: Verify — Step 3: Commit**

```bash
git add web/smoke/05-save-load.rb
git commit -m "$(cat <<'EOF'
test: add Persistence round-trip smoke

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 5.4: Run full smoke suite via chrome-devtools-mcp

- [ ] **Step 1: Sequential automation**

For each smoke file 01-05:
1. Navigate to `http://localhost:8000/`
2. Click Reset Scene to clear state
3. Use file-input upload to load smoke
4. Wait for output to settle
5. Read output panel text via `evaluate_script`
6. Assert the file's expected `PASS` line appears

Document the exact MCP tool calls in `docs/integration-test-protocol.md` so a future executor can re-run identically.

- [ ] **Step 2: Create integration-test-protocol.md**

```markdown
# Integration Test Protocol — picoruby-wasm-ai-repl

Browser: Chrome with Prompt API enabled (chrome://flags/#prompt-api-for-gemini-nano = Enabled).
Server: `rake server` (http://localhost:8000/).

## chrome-devtools-mcp tool sequence per smoke

1. `mcp__plugin_chrome-devtools-mcp_chrome-devtools__navigate_page url=http://localhost:8000/`
2. `mcp__plugin_chrome-devtools-mcp_chrome-devtools__wait_for selector=#status.ready`
3. `mcp__plugin_chrome-devtools-mcp_chrome-devtools__click selector=#btn-reset` (clear scene)
4. `mcp__plugin_chrome-devtools-mcp_chrome-devtools__upload_file selector=#file-input path=web/smoke/<NN>-<name>.rb`
5. `mcp__plugin_chrome-devtools-mcp_chrome-devtools__wait_for selector=#output text=PASS` (or FAIL)
6. `mcp__plugin_chrome-devtools-mcp_chrome-devtools__evaluate_script "document.getElementById('output').textContent"`
7. Assert presence of `smoke <NN>: PASS` in result.
8. `mcp__plugin_chrome-devtools-mcp_chrome-devtools__take_screenshot path=docs/screenshots/smoke-<NN>.png` (for visual smokes)

## Smoke-specific notes

- 01 LanguageModel: requires Gemini Nano model downloaded; first run may stall.
- 02 Translator: requires ja→en pair availability.
- 03 Summarizer: any English source.
- 04 three.js: take screenshot, verify cube + sphere visible.
- 05 save/load: pure Ruby logic, fastest.
```

- [ ] **Step 3: Commit**

```bash
git add docs/integration-test-protocol.md
git commit -m "$(cat <<'EOF'
docs: add integration test protocol for chrome-devtools-mcp

Documents the exact MCP tool sequence to re-run all 5 smoke scripts
from a fresh Claude Code session.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Phase 6: Documentation polish

### Task 6.1: Update README

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Update sections**

Update README:
- "ファイル構成" section: replace v0 tree with v1 tree (web/js/, web/ruby/, web/smoke/, web/test_kit/, docs/)
- New section "アーキテクチャ (v1)" describing the 5 layers
- New section "テスト" describing test_kit + smoke + chrome-devtools-mcp
- New section "ChromeAI module" with usage examples for all 3 APIs

(Keep existing sections about Chrome flags, demo ideas, picoruby-wasm bug workarounds.)

- [ ] **Step 2: Commit**

```bash
git add README.md
git commit -m "$(cat <<'EOF'
docs: update README for v1 architecture

5-layer structure, ChromeAI module usage, test/smoke instructions.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 6.2: Boundary notes — final v1 sweep

- [ ] **Step 1: Append summary entries**

After all phases, write a short retrospective at the bottom of `docs/boundary-notes.md`:

```markdown
## v1 Retrospective (2026-05-04)

### Boundary candidates confirmed
- **L1 ChromeAI** is cleanly separable: zero L2/L3 coupling verified. BaseSession is the smallest reusable foundation.
- **L0 bridge.js helpers** (`aireplRunInMain`, `aireplLog`, etc.) are consumer-specific, NOT gem candidates — they wrap the picoruby-wasm task injection mechanism, not the AI APIs.

### Open questions for v2+
- Should BaseSession own .create? Currently each subclass implements .create separately because option shape differs. Worth revisiting once a 4th API joins.
- Streaming AbortController is exposed as a JS pattern (Esc resets session) but not as Ruby API. v2 candidate.
- Object#constants task-local issue: still unsolved; consumer-side regex parse remains the workaround.

### picoruby-wasm upstream issues to file
- (carry forward from v0 entries above)
- Confirmed in v1: `String#gsub` Regexp arity remains a pain point in `Persistence.parse`.
```

- [ ] **Step 2: Commit**

```bash
git add docs/boundary-notes.md
git commit -m "$(cat <<'EOF'
docs: v1 retrospective in boundary-notes.md

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

### Task 6.3: Final v1 completion check

- [ ] **Step 1: Run through completion criteria from spec section 7**

Verify each:
- [ ] `web/js/`, `web/ruby/` layered ✓ (Tasks 2.1-2.11)
- [ ] L2 doesn't import ChromeAI ✓ (Task 2.13)
- [ ] L1 isolates `JS.global` direct calls ✓ (Tasks 2.6, 3.2, 4.2)
- [ ] LanguageModel works ✓ (smoke 01)
- [ ] Translator works ✓ (smoke 02)
- [ ] Summarizer works ✓ (smoke 03)
- [ ] All v0 features work (save/load/observe/key/three.js) ✓ (Task 2.12 + smokes)
- [ ] 5 smokes pass (manual + chrome-devtools-mcp) ✓ (Phase 5)
- [ ] `boundary-notes.md` ≥ 5 entries ✓ (count entries)
- [ ] README updated ✓ (Task 6.1)

- [ ] **Step 2: Tag v1**

```bash
git tag -a v1 -m "v1: ChromeAI bindings (LanguageModel/Translator/Summarizer) + 5-layer refactor"
```

- [ ] **Step 3: Final summary commit if needed (or skip)**

If there's a tail of small fixes from running the completion check, commit them; otherwise this task is documentation-only.

---

## Stash recovery (post-v1)

The v0 work-in-progress stash from Task 0.1 may now be safely dropped:

```bash
git stash list                                   # confirm what was there
git stash drop                                   # if certain it's superseded
# OR keep it:  git stash show -p stash@{0} > /tmp/v0-wip.patch  &&  git stash drop
```

---

## File map summary

| Path | Layer | Created in Task |
|------|-------|-----------------|
| `web/index.html` | shell | 2.12 (rewritten) |
| `web/style.css` | unchanged | — |
| `web/server.rb` | unchanged | — |
| `web/js/three-setup.js` | L0 | 2.1 |
| `web/js/bridge.js` | L0 | 2.2 |
| `web/js/keys.js` | L0 | 2.3 |
| `web/js/picoruby-loader.js` | L0 | 2.4 |
| `web/ruby/chrome_ai.rb` | L1 | 2.6 / 3.2 / 4.2 / 4.4 |
| `web/ruby/repl.rb` | L2 | 2.8 |
| `web/ruby/ai_flow.rb` | L3 | 2.9 |
| `web/ruby/playground.rb` | L4 | 2.10 |
| `web/ruby/boot.rb` | entry | 2.11 |
| `web/test/index.html` | test runner | 1.3 |
| `web/test_kit/test_kit.rb` | test framework | 1.2 |
| `web/test_kit/test_kit_test.rb` | self-test | 1.1 |
| `web/test_kit/chrome_ai_test.rb` | unit | 2.5 / 3.1 / 4.1 |
| `web/test_kit/repl_test.rb` | unit | 2.7 |
| `web/smoke/01-language-model.rb` | smoke | 5.1 |
| `web/smoke/02-translator.rb` | smoke | 3.3 |
| `web/smoke/03-summarizer.rb` | smoke | 4.3 |
| `web/smoke/04-three-demo.rb` | smoke | 5.2 |
| `web/smoke/05-save-load.rb` | smoke | 5.3 |
| `docs/boundary-notes.md` | docs | 0.3 + 2.13 + 4.4 + 6.2 |
| `docs/integration-test-protocol.md` | docs | 5.4 |
| `README.md` | docs | 6.1 (updated) |
