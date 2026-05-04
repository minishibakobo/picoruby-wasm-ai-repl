import * as THREE from 'three';

const canvas = document.getElementById('canvas');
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
  for (const obj of animatedObjects) {
    if (obj.userData && typeof obj.userData.tick === 'function') {
      try { obj.userData.tick(t); } catch (e) { /* ignore */ }
    } else {
      obj.rotation.x = t * 0.4;
      obj.rotation.y = t * 0.6;
    }
  }
  renderer.render(scene, camera);
  requestAnimationFrame(tick);
}
tick();

window.THREE = THREE;
window.scene = scene;
window.animatedObjects = animatedObjects;

function clearChildren(el) {
  while (el.firstChild) el.removeChild(el.firstChild);
}

window.run = function(code) {
  if (!window.picorubyModule || !window.picorubyModule.ccall) {
    log('picoruby not ready', 'error');
    return -1;
  }
  const cleaned = code
    .split('\n')
    .filter(line => !line.trim().match(/^```/))
    .join('\n');
  const wrapped =
    "class Object\n" +
    "  begin\n" +
    cleaned + "\n" +
    "  rescue => __e\n" +
    "    JS.global[:_lastError] = __e.class.to_s + ': ' + __e.message\n" +
    "  end\n" +
    "end\n";
  window._lastError = null;
  const taskId = window.picorubyModule.ccall(
    'picorb_create_task', 'number', ['string'], [wrapped]
  );
  setTimeout(() => {
    if (window._lastError) {
      log('Error: ' + window._lastError, 'error');
      window._lastError = null;
    }
  }, 200);
  return taskId;
};
window._lastError = null;

window.insertAt = function(ta, text) {
  const start = ta.selectionStart;
  const val = ta.value;
  ta.value = val.slice(0, start) + text + val.slice(start);
  ta.selectionStart = ta.selectionEnd = start + text.length;
};

window.log = function(text, kind) {
  const out = document.getElementById('output');
  const div = document.createElement('div');
  div.className = 'log-entry ' + (kind || 'info');
  div.textContent = String(text);
  out.appendChild(div);
  out.scrollTop = out.scrollHeight;
};
const log = window.log;

window.resetScene = function() {
  while (animatedObjects.length) {
    const obj = animatedObjects.pop();
    scene.remove(obj);
    if (obj.geometry) obj.geometry.dispose();
    if (obj.material) {
      if (Array.isArray(obj.material)) obj.material.forEach(m => m.dispose());
      else obj.material.dispose();
    }
  }
  clearChildren(document.getElementById('output'));
};

function isCommentOnly(text) {
  const lines = text.split('\n');
  let hasContent = false;
  for (let i = 0; i < lines.length; i++) {
    const t = lines[i].trim();
    if (t.length === 0) continue;
    if (t.charAt(0) !== '#') return false;
    hasContent = true;
  }
  return hasContent;
}

const SYSTEM_PROMPT =
  "You write PicoRuby (mruby) code for three.js. Output ONLY Ruby code. No markdown, no prose, no code fences.\n" +
  "The VM is persistent: classes defined in one run survive to the next.\n" +
  "Each run is wrapped in `class Object; ...; end` automatically.\n" +
  "\n" +
  "Available helpers (already defined in Lib):\n" +
  "  Lib.cube(color_hex_int)    # returns mesh, adds to scene, auto-rotates\n" +
  "  Lib.sphere(color_hex_int)  # same but sphere\n" +
  "\n" +
  "Or raw three.js:\n" +
  "  T = JS.global[:THREE]\n" +
  "  S = JS.global[:scene]\n" +
  "  A = JS.global[:animatedObjects]   # push here for auto-rotation\n" +
  "\n" +
  "Color values: integer hex literals only, e.g. 0xff3333.\n" +
  "Identifiers: ASCII only.\n" +
  "\n" +
  "FORBIDDEN (causes runtime errors in PicoRuby:wasm):\n" +
  "  defined?  Hash#fetch  String#reverse  String#rjust\n" +
  "  inline rescue  proc  lambda  ->  Math::PI\n" +
  "  String#gsub with Regexp  module_function  Array#none?\n" +
  "\n" +
  "Output ONLY the Ruby code, starting from the first line.";

let abortController = null;
let languageModelSession = null;

function setStatus(text, cls) {
  const s = document.getElementById('status');
  s.textContent = text;
  s.className = cls || '';
}

async function runWithAI(commentText, textarea) {
  setStatus('generating…', 'busy');
  abortController = new AbortController();
  const signal = abortController.signal;

  try {
    if (!languageModelSession) {
      languageModelSession = await window.LanguageModel.create({
        systemPrompt: SYSTEM_PROMPT
      });
    }

    const stream = languageModelSession.promptStreaming(commentText);
    const reader = stream.getReader();

    textarea.selectionStart = textarea.selectionEnd = textarea.value.length;
    if (textarea.value.length > 0 && !textarea.value.endsWith('\n')) {
      window.insertAt(textarea, '\n');
    }

    let done = false;
    while (!done) {
      if (signal.aborted) break;
      const { value, done: readerDone } = await reader.read();
      done = readerDone;
      if (value) window.insertAt(textarea, value);
    }
    reader.releaseLock();

    if (!signal.aborted) {
      setStatus('running…', 'busy');
      window.run(textarea.value);
      setStatus('ready', 'ready');
    } else {
      setStatus('aborted', '');
    }
  } catch (err) {
    if (err && err.name === 'AbortError') {
      setStatus('aborted', '');
    } else {
      log('AI error: ' + (err && err.message ? err.message : err), 'error');
      setStatus('error', 'error');
    }
  } finally {
    abortController = null;
  }
}

document.addEventListener('DOMContentLoaded', () => {
  const editor = document.getElementById('editor');

  editor.addEventListener('keydown', (e) => {
    if (e.key === 'Enter' && e.shiftKey && (e.metaKey || e.ctrlKey)) {
      e.preventDefault();
    }
  }, true);

  editor.addEventListener('keydown', (e) => {
    if (e.key === 'Enter' && e.shiftKey && (e.metaKey || e.ctrlKey)) {
      e.preventDefault();
      const text = editor.value;
      if (isCommentOnly(text)) {
        runWithAI(text, editor);
      } else if (text.trim().length > 0) {
        setStatus('running…', 'busy');
        window.run(text);
        setStatus('ready', 'ready');
      }
    } else if (e.key === 'Escape') {
      if (abortController) abortController.abort();
    }
  });

  document.getElementById('btn-reset').addEventListener('click', () => {
    window.resetScene();
  });
});

async function bootPicoRuby() {
  const tags = Array.from(document.querySelectorAll('script[type="text/picoruby"]'));
  const sources = [];
  for (const tag of tags) {
    if (tag.src) {
      const resp = await fetch(tag.src);
      if (!resp.ok) throw new Error('Failed to fetch ' + tag.src + ' (' + resp.status + ')');
      sources.push(await resp.text());
    } else {
      sources.push(tag.textContent || '');
    }
  }

  if (sources.length > 0) {
    const program = "class Object\n" + sources.join("\n") + "\nend\n";
    const rubyScript = document.createElement('script');
    rubyScript.type = 'text/ruby';
    rubyScript.textContent = program;
    document.body.appendChild(rubyScript);
  }

  await new Promise((resolve, reject) => {
    const loaderScript = document.createElement('script');
    loaderScript.src = 'https://cdn.jsdelivr.net/npm/@picoruby/wasm-wasi@latest/dist/init.iife.js';
    loaderScript.onload = resolve;
    loaderScript.onerror = () => reject(new Error('Failed to load PicoRuby IIFE'));
    document.body.appendChild(loaderScript);
  });

  await new Promise((resolve) => {
    const interval = setInterval(() => {
      if (window.picorubyModule && window.picorubyModule.ccall) {
        clearInterval(interval);
        resolve();
      }
    }, 100);
  });

  setStatus('ready', 'ready');
}

bootPicoRuby().catch(err => {
  setStatus('load error', 'error');
  log('Boot error: ' + err.message, 'error');
});
