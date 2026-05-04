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
window._aiAborted = false;

window.setStatus = function(text, cls) {
  const s = document.getElementById('status');
  s.textContent = text;
  s.className = cls || '';
};

window.log = function(text, kind) {
  const out = document.getElementById('output');
  const div = document.createElement('div');
  div.className = 'log-entry ' + (kind || 'info');
  div.textContent = String(text);
  out.appendChild(div);
  out.scrollTop = out.scrollHeight;
};

window.insertAt = function(ta, text) {
  const start = ta.selectionStart;
  const val = ta.value;
  ta.value = val.slice(0, start) + text + val.slice(start);
  ta.selectionStart = ta.selectionEnd = start + text.length;
};

window.appendInspect = function(text) {
  const out = document.getElementById('inspect-output');
  out.appendChild(document.createTextNode(String(text)));
  out.scrollTop = out.scrollHeight;
};

window.clearInspect = function() {
  const out = document.getElementById('inspect-output');
  while (out.firstChild) out.removeChild(out.firstChild);
  const dump = document.getElementById('inspect-dump');
  if (dump) dump.textContent = '';
};

window.setInspectDump = function(jsonStr) {
  const dump = document.getElementById('inspect-dump');
  if (!dump) return;
  if (!jsonStr) { dump.textContent = ''; return; }
  try {
    dump.textContent = JSON.stringify(JSON.parse(jsonStr), null, 2);
  } catch (e) {
    dump.textContent = jsonStr;
  }
};

window.setInspectableList = function(jsonStr) {
  const container = document.getElementById('inspect-list');
  if (!container) return;
  while (container.firstChild) container.removeChild(container.firstChild);
  if (!jsonStr) { container.classList.remove('active'); return; }
  let data;
  try { data = JSON.parse(jsonStr); } catch (e) { container.classList.remove('active'); return; }
  const sections = [['ruby', 'Top-level constants'], ['lib', 'Lib namespace'], ['js', 'JS.global keys']];
  for (const [key, label] of sections) {
    if (!data[key] || data[key].length === 0) continue;
    const head = document.createElement('span');
    head.className = 'inspect-section-label';
    head.textContent = label;
    container.appendChild(head);
    for (const name of data[key]) {
      const chip = document.createElement('button');
      chip.className = 'inspect-chip';
      chip.textContent = name;
      chip.addEventListener('click', () => {
        document.getElementById('inspect-target').value = name;
        container.classList.remove('active');
      });
      container.appendChild(chip);
    }
  }
  container.classList.add('active');
};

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
  const out = document.getElementById('output');
  while (out.firstChild) out.removeChild(out.firstChild);
  if (window.clearInspect) window.clearInspect();
};

function buildWrap(code, autoStatusReady) {
  const cleaned = code.split('\n').filter(l => !l.trim().match(/^```/)).join('\n');
  return "class Object\n" +
    "  begin\n" +
    cleaned + "\n" +
    (autoStatusReady ? "    JS.global.setStatus('ready', 'ready')\n" : '') +
    "  rescue => __e\n" +
    "    JS.global.log(__e.class.to_s + ': ' + __e.message, 'error')\n" +
    "    JS.global.setStatus('error', 'error')\n" +
    "  end\n" +
    "end\n";
}

window.run = function(code) {
  if (!window.picorubyModule || !window.picorubyModule.ccall) {
    window.log('picoruby not ready', 'error');
    return -1;
  }
  return window.picorubyModule.ccall(
    'picorb_create_task', 'number', ['string'], [buildWrap(code, false)]
  );
};

window.scheduleRun = function(code) {
  setTimeout(() => {
    if (!window.picorubyModule || !window.picorubyModule.ccall) {
      window.log('picoruby not ready', 'error');
      return;
    }
    window.picorubyModule.ccall(
      'picorb_create_task', 'number', ['string'], [buildWrap(code, true)]
    );
  }, 0);
};

document.addEventListener('DOMContentLoaded', () => {
  const editor = document.getElementById('editor');
  editor.addEventListener('keydown', (e) => {
    if (e.key === 'Enter' && e.shiftKey && (e.metaKey || e.ctrlKey)) {
      e.preventDefault();
      window.run('App.handle_run');
    } else if (e.key === 'Escape') {
      window._aiAborted = true;
    }
  }, true);

  document.getElementById('btn-reset').addEventListener('click', () => {
    window.run('App.reset');
  });

  document.querySelectorAll('.tab').forEach((btn) => {
    btn.addEventListener('click', () => {
      const target = btn.dataset.tab;
      document.querySelectorAll('.tab').forEach((b) => b.classList.toggle('active', b === btn));
      document.querySelectorAll('.tab-pane').forEach((p) => {
        const isTarget = (target === 'console' && p.id === 'output') ||
                         (target === 'inspect' && p.id === 'inspect-pane');
        p.classList.toggle('active', isTarget);
      });
    });
  });

  document.getElementById('btn-list').addEventListener('click', () => {
    window.run('App.list_inspectable_to_js');
  });

  document.getElementById('btn-inspect').addEventListener('click', () => {
    const expr = document.getElementById('inspect-target').value.trim();
    const depth = parseInt(document.getElementById('inspect-depth').value, 10) || 2;
    const context = document.getElementById('inspect-context').value || '';
    if (!expr) {
      window.clearInspect();
      window.appendInspect('nothing to inspect — type an expression first');
      return;
    }
    const code = 'App.handle_inspect((' + expr + '), ' + depth + ', ' + JSON.stringify(context) + ')';
    window.run(code);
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
  await new Promise((resolve, reject) => {
    let elapsed = 0;
    const interval = setInterval(() => {
      if (window.picorubyModule && window.picorubyModule.ccall) {
        clearInterval(interval);
        resolve();
        return;
      }
      elapsed += 100;
      if (elapsed >= 30000) {
        clearInterval(interval);
        reject(new Error('PicoRuby load timeout (30s)'));
      }
    }, 100);
  });
  window.run('App.boot');
}

bootPicoRuby().catch(err => {
  window.setStatus('load error', 'error');
  window.log('Boot error: ' + err.message, 'error');
});
