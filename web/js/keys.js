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
