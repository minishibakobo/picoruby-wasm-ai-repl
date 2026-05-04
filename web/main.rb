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
    "Output PicoRuby code only. No prose, no markdown, no code fences, no other languages.\n" +
    "Helpers: Lib.cube(c), Lib.sphere(c) where c is hex int like 0xff3333.\n" +
    "Raw three.js: T = JS.global[:THREE], S = JS.global[:scene], A = JS.global[:animatedObjects].\n" +
    "Forbidden: defined?, Hash#fetch, proc, lambda, ->, Math::PI, module_function, Array#none?, inline rescue."

  FEW_SHOT_EXAMPLES = [
    {role: "user", content: "# red cube"},
    {role: "assistant", content: "Lib.cube(0xff3333)"},
    {role: "user", content: "# blue sphere"},
    {role: "assistant", content: "Lib.sphere(0x3366ff)"},
    {role: "user", content: "# 3 cubes in a row, rainbow"},
    {role: "assistant", content: "[0xff0000, 0x00ff00, 0x0000ff].each_with_index do |c, i|\n  m = Lib.cube(c)\n  m[:position].set(i * 1.5 - 1.5, 0, 0)\nend"}
  ]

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
      initial = [{role: "system", content: SYSTEM_PROMPT}] + FEW_SHOT_EXAMPLES
      opts = JS::Bridge.to_js({initialPrompts: initial, temperature: 0.2, topK: 1})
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
