// L0: Load PicoRuby.wasm via @picoruby/wasm-wasi iife loader and inject all
// managed Ruby source files (script[type="text/picoruby"][src]) for the
// loader to auto-execute.
//
// Plan deviation: the v1 plan suggested an ESM CDN entrypoint
// (npm/picoruby/dist/picoruby.js + PicoRuby() factory), but v0 already runs
// reliably on the @picoruby/wasm-wasi iife loader (which auto-injects all
// <script type="text/ruby"> tags via picorb_create_task). We keep the iife
// path. See docs/boundary-notes.md (2026-05-04 CDN entry).
//
// We use type="text/picoruby" for managed source files so the iife loader
// does not race-execute them as plain text/ruby. We then collect them and
// emit a single <script type="text/ruby"> with the wrapped program.

(async () => {
  const tags = Array.from(document.querySelectorAll('script[type="text/picoruby"]'));
  const sources = [];
  for (const t of tags) {
    if (t.src) {
      const r = await fetch(t.src);
      if (!r.ok) throw new Error('Failed to load ' + t.src + ' (' + r.status + ')');
      sources.push(await r.text());
    } else {
      sources.push(t.textContent || '');
    }
  }

  if (sources.length > 0) {
    // Wrap in `class Object` because picorb_create_task inherits target_class
    // from the calling proc (NOT Object). Without this, top-level module/class
    // definitions land in a weird scope where Object.const_defined? lies.
    const program = "class Object\n" + sources.join("\n") + "\nend\n";
    const ruby = document.createElement('script');
    ruby.type = 'text/ruby';
    ruby.textContent = program;
    document.body.appendChild(ruby);
  }

  const loader = document.createElement('script');
  loader.src = 'https://cdn.jsdelivr.net/npm/@picoruby/wasm-wasi@latest/dist/init.iife.js';
  loader.onerror = () => {
    const pre = document.getElementById('preloader');
    if (pre) {
      const msg = pre.querySelector('.msg');
      if (msg) msg.textContent = 'PicoRuby.wasm のロードに失敗';
    }
  };
  document.body.appendChild(loader);
})();
