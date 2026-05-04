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
  @@inspect_session = nil

  SYSTEM_PROMPT =
    "ALWAYS reply with PicoRuby code. The reply IS Ruby code, plain text, executable as-is.\n" +
    "ALWAYS start the reply with `Lib.`, `[`, `(`, or a Ruby identifier letter.\n" +
    "ALWAYS keep the reply short: 1 line preferred, up to 10 lines maximum.\n" +
    "ALWAYS use `Lib.cube(c)` or `Lib.sphere(c)` where c is a hex integer like 0xff3333.\n" +
    "ALWAYS use `JS.global[:THREE]`, `JS.global[:scene]`, `JS.global[:animatedObjects]` for raw three.js.\n" +
    "ALWAYS rely on auto-rotation: meshes returned by Lib.cube and Lib.sphere already spin in the render loop, so the reply for a request like 'rotating red cube' is simply `Lib.cube(0xff3333)`.\n" +
    "ALWAYS write decimal floats for angles (use 0.785 for a quarter turn, 1.571 for a half turn, 3.14159 for pi).\n" +
    "ALWAYS reply in English ASCII only. The output is RUBY ONLY."

  FEW_SHOT_EXAMPLES = [
    {role: "user", content: "# red cube"},
    {role: "assistant", content: "Lib.cube(0xff3333)"},
    {role: "user", content: "# rotating red cube"},
    {role: "assistant", content: "Lib.cube(0xff3333)"},
    {role: "user", content: "# spinning blue sphere"},
    {role: "assistant", content: "Lib.sphere(0x3366ff)"},
    {role: "user", content: "# green cube"},
    {role: "assistant", content: "Lib.cube(0x33cc66)"},
    {role: "user", content: "# yellow sphere"},
    {role: "assistant", content: "Lib.sphere(0xffdd33)"},
    {role: "user", content: "# 3 cubes in a row rainbow"},
    {role: "assistant", content: "[0xff0000, 0x00ff00, 0x0000ff].each_with_index do |c, i|\n  m = Lib.cube(c)\n  m[:position].set(i * 1.5 - 1.5, 0, 0)\nend"},
    {role: "user", content: "# big purple cube"},
    {role: "assistant", content: "m = Lib.cube(0x9933ff)\nm[:scale].set(2, 2, 2)"},
    {role: "user", content: "# white sphere on top"},
    {role: "assistant", content: "m = Lib.sphere(0xffffff)\nm[:position].set(0, 1.5, 0)"}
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
    if @@inspect_session
      begin
        @@inspect_session.destroy
      rescue
      end
      @@inspect_session = nil
    end
    JS.global.clearInspect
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
      opts = JS::Bridge.to_js({
        initialPrompts: initial,
        temperature: 0.2,
        topK: 1,
        expectedInputs: [{type: "text", languages: ["en"]}],
        expectedOutputs: [{type: "text", languages: ["en"]}]
      })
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

  def self.collect_app_objects
    arr = JS.global[:animatedObjects]
    n = arr[:length].to_i
    result = []
    i = 0
    while i < n
      obj = arr[i]
      type_str = "mesh"
      geom = obj[:geometry]
      if geom
        type_id = geom[:type].to_s
        if type_id == "BoxGeometry"
          type_str = "cube"
        elsif type_id == "SphereGeometry"
          type_str = "sphere"
        end
      end
      mat = obj[:material]
      color_int = 0
      if mat && mat[:color]
        color_int = mat[:color][:getHex].call.to_i
      end
      pos = obj[:position]
      scl = obj[:scale]
      result.push(Inspector.mesh_hash(
        type_str,
        color_int,
        pos[:x].to_f, pos[:y].to_f, pos[:z].to_f,
        scl[:x].to_f, scl[:y].to_f, scl[:z].to_f
      ))
      i = i + 1
    end
    result
  end

  def self.handle_inspect
    JS.global.clearInspect
    if JS.global[:LanguageModel].nil?
      JS.global.appendInspect(Inspector::UNAVAILABLE_MESSAGE)
      JS.global.setStatus("error", "error")
      return
    end
    snapshot = collect_app_objects
    if snapshot.length == 0
      JS.global.appendInspect(Inspector::EMPTY_MESSAGE)
      JS.global.setStatus("ready", "ready")
      return
    end
    snapshot_json = Inspector.encode_json(snapshot)
    inspect_stream(snapshot_json)
  rescue => e
    JS.global.appendInspect("\n[inspector error: " + e.class.to_s + ": " + e.message + "]")
    JS.global.setStatus("error", "error")
  end

  def self.inspect_stream(snapshot_json)
    JS.global.setStatus("inspecting…", "busy")
    JS.global[:_aiAborted] = false
    if @@inspect_session.nil?
      opts = JS::Bridge.to_js({
        initialPrompts: Inspector.initial_prompts,
        temperature: 0.4,
        topK: 3,
        expectedInputs: [{type: "text", languages: ["en"]}],
        expectedOutputs: [{type: "text", languages: ["en"]}]
      })
      @@inspect_session = JS.global[:LanguageModel].create(opts).await
    end
    reader = @@inspect_session.promptStreaming(snapshot_json).getReader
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
        JS.global.appendInspect(v)
      end
    end
    reader.releaseLock
    if aborted
      JS.global.setStatus("aborted", "")
    else
      JS.global.setStatus("ready", "ready")
    end
  end
end
