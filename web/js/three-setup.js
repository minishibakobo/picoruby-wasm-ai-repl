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
