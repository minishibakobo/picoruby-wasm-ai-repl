# Integration Test Protocol — picoruby-wasm-ai-repl

Browser: Chrome with Prompt API enabled (`chrome://flags/#prompt-api-for-gemini-nano = Enabled`).
Server: `rake server` (default `http://localhost:8000/` — adjust if a different port is in use, e.g. 18801).

## Unit tests (TestKit)

1. `mcp__plugin_chrome-devtools-mcp_chrome-devtools__navigate_page url=http://localhost:<PORT>/test/`
2. `mcp__plugin_chrome-devtools-mcp_chrome-devtools__wait_for text="TOTAL:"`
3. Read the snapshot. `TOTAL: pass=N fail=0 error=0` is the green state.

Current expected (v1): `TOTAL: pass=19 fail=0 error=0` covering SmokeTest, ChromeAILanguageModelTest, ChromeAITranslatorTest, ChromeAISummarizerTest, ReplPersistenceTest.

## Smoke scripts

For each `web/smoke/<NN>-<name>.rb` (01..05):

1. `mcp__plugin_chrome-devtools-mcp_chrome-devtools__navigate_page url=http://localhost:<PORT>/`
2. `mcp__plugin_chrome-devtools-mcp_chrome-devtools__wait_for text="ready"`
3. (Optional) reset state by clicking `#btn-reset` (only needed between three.js smokes).
4. Load the smoke. Either:
   - via `mcp__plugin_chrome-devtools-mcp_chrome-devtools__upload_file selector=#file-input path=web/smoke/<NN>-<name>.rb`
   - or via `evaluate_script` that does `fetch('smoke/<NN>-<name>.rb').then(r => r.text()).then(t => { const f = new File([t], '<NN>-<name>.rb', {type: 'text/x-ruby'}); return window.aireplLoadFile(f); })`
5. `mcp__plugin_chrome-devtools-mcp_chrome-devtools__wait_for text="smoke <NN>: PASS"` (or "FAIL")
6. `evaluate_script "document.getElementById('output').textContent"` and assert the `smoke <NN>: PASS` line is present.
7. (Optional, smoke 04 only) `mcp__plugin_chrome-devtools-mcp_chrome-devtools__take_screenshot path=docs/screenshots/smoke-04.png`.

## Smoke-specific notes

- **01 LanguageModel** — requires Gemini Nano model downloaded on the host Chrome; first run may stall while the model unpacks. Streaming smoke (`01b`) emits >=1 chunk; PASS requires both `01a` and `01b`.
- **02 Translator** — requires the `ja → en` language pair to be available in `chrome://on-device-translation`. First run downloads the pair (long stall possible).
- **03 Summarizer** — works on any English source. PASS condition: summary string is non-empty and not equal to the input.
- **04 three.js demo** — pure DOM/three.js, no AI. Visual check via screenshot. Take it after `wait_for "smoke 04: PASS"`.
- **05 save/load** — pure Ruby (Repl::Persistence). Fastest smoke; doubles as a unit-style sanity check on top of the test_kit specs.

## Expected total run time

- Unit tests: <2 s
- Smoke 04 + 05: <1 s each
- Smoke 01–03: depends on AI model availability; first invocation can take 30+ seconds, subsequent runs <5 s.
