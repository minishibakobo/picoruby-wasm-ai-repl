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

window.aireplRunString = function(s) {
  if (!window.picorubyModule || !window.picorubyModule.ccall) {
    console.error('[airepl] picorubyModule not ready');
    return -1;
  }
  window._aireplLastError = null;
  const cleaned = String(s)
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
