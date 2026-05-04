# L3: AI-driven completion flow. Composes L1 (ChromeAI::LanguageModel) and
# L2 (Repl::Editor / Repl::Output). v1 uses LanguageModel only.

module AIFlow
  SYSTEM_PROMPT = <<~PROMPT
    You write PicoRuby (mruby) code for three.js. Output ONLY Ruby. No markdown, no prose.
    The VM is PERSISTENT: classes, methods, and constants you define survive across runs.
    Each Run is wrapped in `class Object; ...; end` so top-level constructs land on Object.
    JS interop:
      JS.global[:THREE]              # three.js namespace
      JS.global[:scene]              # active scene
      JS.global[:animatedObjects]    # array; pushed objects auto-rotate
      JS.global.aireplResetScene     # remove all user-added objects
    Recommended pattern (defines a reusable class on Object):
      class Lib
        T = JS.global[:THREE]
        S = JS.global[:scene]
        A = JS.global[:animatedObjects]
        def self.cube(color)
          g = T[:BoxGeometry].new(1,1,1)
          m = T[:MeshStandardMaterial].new(JS::Bridge.to_js({color: color}))
          mesh = T[:Mesh].new(g, m); S.add(mesh); A.push(mesh); mesh
        end
      end
    Then later runs can do: Lib.cube(0xff3333)
    Color values: integer hex literals like 0xff3333. Never parse color strings.
    Identifiers: ASCII only. Never use Japanese identifiers.
    Forbidden methods: defined?, Hash#fetch, String#reverse, String#rjust, inline rescue, proc, lambda, Math::PI.
    String#gsub takes only a String pattern (no Regexp) — chain string gsubs.
  PROMPT

  @session = nil

  def self.session
    @session
  end

  def self.ensure_session
    @session ||= ChromeAI::LanguageModel.create(systemPrompt: SYSTEM_PROMPT)
  end

  def self.reset_session
    @session.destroy if @session
    @session = nil
  end

  def self.complete_then_run
    code = Repl::Editor.value
    has_comment = code.split("\n").any? { |l| l.strip.start_with?("#") }
    if has_comment
      stream_completion_into_editor(code)
    end
    Repl::Runner.run_current
  end

  def self.stream_completion_into_editor(prompt_text)
    ensure_session.prompt_streaming(prompt_text) do |chunk|
      Repl::Editor.insert_at_cursor(chunk.to_s)
    end
  end
end
