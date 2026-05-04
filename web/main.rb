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

class App
  @@session = nil

  SYSTEM_PROMPT =
    "You write PicoRuby (mruby) code for three.js. Output ONLY Ruby code. No markdown, no prose, no code fences.\n" +
    "The VM is persistent: classes defined in one run survive to the next.\n" +
    "Each run is wrapped in `class Object; ...; end` automatically.\n" +
    "\n" +
    "Available helpers (already defined in Lib):\n" +
    "  Lib.cube(color_hex_int)\n" +
    "  Lib.sphere(color_hex_int)\n" +
    "\n" +
    "Or raw three.js:\n" +
    "  T = JS.global[:THREE]\n" +
    "  S = JS.global[:scene]\n" +
    "  A = JS.global[:animatedObjects]\n" +
    "\n" +
    "Color values: integer hex literals only, e.g. 0xff3333.\n" +
    "Identifiers: ASCII only.\n" +
    "\n" +
    "FORBIDDEN (causes runtime errors in PicoRuby:wasm):\n" +
    "  defined?  Hash#fetch  String#reverse  String#rjust\n" +
    "  inline rescue  proc  lambda  ->  Math::PI\n" +
    "  String#gsub with Regexp  module_function  Array#none?\n" +
    "\n" +
    "Output ONLY the Ruby code, starting from the first line."

  def self.boot
    JS.global.setStatus("ready", "ready")
    if JS.global[:LanguageModel].nil?
      JS.global.log("Prompt API not available. Direct code execution works; for AI generation enable chrome://flags/#prompt-api-for-gemini-nano and reload.", "info")
    end
  end

  def self.handle_run
    editor = JS.global[:document].getElementById("editor")
    text = editor[:value].to_s
    if comment_only?(text)
      stream_then_schedule(text, editor)
    elsif text.strip.length > 0
      JS.global.setStatus("running…", "busy")
      JS.global.scheduleRun(text)
    end
  end

  def self.reset
    JS.global.resetScene
    if @@session
      begin
        @@session.destroy
      rescue
      end
      @@session = nil
    end
    JS.global.setStatus("ready", "ready")
  end

  def self.comment_only?(text)
    has_content = false
    text.split("\n").each do |line|
      stripped = line.strip
      next if stripped.length == 0
      return false if stripped[0] != "#"
      has_content = true
    end
    has_content
  end

  def self.stream_then_schedule(comment_text, editor)
    if JS.global[:LanguageModel].nil?
      JS.global.log("Prompt API not available", "error")
      JS.global.setStatus("error", "error")
      return
    end

    JS.global.setStatus("generating…", "busy")
    JS.global[:_aiAborted] = false

    if @@session.nil?
      opts = JS::Bridge.to_js({systemPrompt: SYSTEM_PROMPT})
      @@session = JS.global[:LanguageModel].create(opts).await
    end

    end_pos = editor[:value][:length].to_i
    editor[:selectionStart] = end_pos
    editor[:selectionEnd] = end_pos
    val = editor[:value].to_s
    if end_pos > 0 && val[-1] != "\n"
      JS.global.insertAt(editor, "\n")
    end

    reader = @@session.promptStreaming(comment_text).getReader

    aborted = false
    loop do
      if JS.global[:_aiAborted] == true
        aborted = true
        break
      end
      chunk = reader.read.await
      break if chunk[:done] == true
      v = chunk[:value]
      if !v.nil?
        JS.global.insertAt(editor, v)
      end
    end
    reader.releaseLock

    if aborted
      JS.global.setStatus("aborted", "")
    else
      JS.global.setStatus("running…", "busy")
      JS.global.scheduleRun(editor[:value].to_s)
    end
  rescue => e
    JS.global.log("AI error: " + e.message, "error")
    JS.global.setStatus("error", "error")
  end
end
