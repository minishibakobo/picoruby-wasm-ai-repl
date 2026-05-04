# L2: REPL framework. Owns editor I/O, run mechanism, output panel,
# session save/load, and observation. MUST NOT import L1 (ChromeAI) or
# L3 (AIFlow). AI features are composed at L3.

module Repl
  module Editor
    def self.textarea
      JS.global[:document].getElementById("editor")
    end

    def self.value
      textarea[:value].to_s
    end

    def self.set_value(s)
      textarea[:value] = s
    end

    def self.insert_at_cursor(text)
      JS.global.aireplInsert(textarea, text)
    end
  end

  module Runner
    def self.run_current
      JS.global.aireplRunInMain(Editor.textarea)
    end

    def self.run_string(s)
      fake = { value: s }
      JS.global.aireplRunInMain(JS::Bridge.to_js(fake))
    end
  end

  module Output
    def self.log(text)
      JS.global.aireplLog(text.to_s)
    end
  end

  module Persistence
    SEPARATOR_PREFIX = "# ============ run "

    def self.format(runs)
      header = "# picoruby-wasm-ai-repl session export\n# replay: paste into the editor or load file with picoruby-shell\n\n"
      parts = []
      runs.each_with_index do |code, i|
        parts << "#{SEPARATOR_PREFIX}#{i + 1} ============\n#{code}"
      end
      header + parts.join("\n\n") + "\n"
    end

    def self.parse(text)
      runs = []
      buffer = []
      text.split("\n").each do |line|
        stripped = line.strip
        if stripped.start_with?(SEPARATOR_PREFIX) || (stripped.start_with?("# =") && stripped.include?("run "))
          runs << buffer.join("\n") if buffer.any?
          buffer = []
        else
          buffer << line
        end
      end
      runs << buffer.join("\n") if buffer.any?
      runs.reject! do |code|
        has_non_comment = code.split("\n").any? { |l| t = l.strip; t.length > 0 && !t.start_with?("#") }
        !has_non_comment
      end
      runs
    end

    def self.download
      JS.global.aireplDownload
    end
  end

  module Observer
    def self.observe
      Output.log("=== Repl::Observer.observe ===")
      lines = JS.global.aireplObserveLines.to_a
      if lines.empty?
        Output.log("(まだ class が定着してへん)")
        return 0
      end
      lines.each { |l| Output.log(l.to_s) }
      lines.length
    end
  end
end
