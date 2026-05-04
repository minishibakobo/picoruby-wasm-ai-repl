# L1: Chrome built-in AI bindings. The only Ruby layer that touches
# JS.global[:LanguageModel] etc. directly.
#
# Design: each API gets a Session-like object. .await is hidden behind
# Ruby-style synchronous methods. Streaming is exposed as a block API.

module ChromeAI
  module_function

  def to_js_options(hash)
    return nil if hash.nil?
    JS::Bridge.to_js(hash)
  end

  class LanguageModel
    def self.create(options = nil)
      js_session = JS.global[:LanguageModel].create(*[ChromeAI.to_js_options(options)].compact).await
      Session.new(js_session)
    end

    class Session
      def initialize(js_session)
        @js = js_session
      end

      def prompt(text)
        @js.prompt(text.to_s).await.to_s
      end

      def prompt_streaming(text)
        reader = @js.promptStreaming(text.to_s).getReader
        loop do
          chunk = reader.read.await
          break if chunk[:done] == true
          value = chunk[:value]
          yield value if block_given?
        end
        nil
      end

      def destroy
        @js.destroy if @js.respond_to?(:destroy)
        @js = nil
      end
    end
  end

  class Translator
    # options: { sourceLanguage: "ja", targetLanguage: "en" }
    def self.create(options)
      js_session = JS.global[:Translator].create(ChromeAI.to_js_options(options)).await
      Session.new(js_session)
    end

    class Session
      def initialize(js_session)
        @js = js_session
      end

      def translate(text)
        @js.translate(text.to_s).await.to_s
      end

      def destroy
        @js.destroy if @js.respond_to?(:destroy)
        @js = nil
      end
    end
  end

  class Summarizer
    # options: { type: "key-points" | "tl;dr" | "headline" | "teaser",
    #            format: "plain-text" | "markdown",
    #            length: "short" | "medium" | "long" }
    def self.create(options = nil)
      js_session = JS.global[:Summarizer].create(*[ChromeAI.to_js_options(options)].compact).await
      Session.new(js_session)
    end

    class Session
      def initialize(js_session)
        @js = js_session
      end

      def summarize(text, options = nil)
        if options
          @js.summarize(text.to_s, ChromeAI.to_js_options(options)).await.to_s
        else
          @js.summarize(text.to_s).await.to_s
        end
      end

      def destroy
        @js.destroy if @js.respond_to?(:destroy)
        @js = nil
      end
    end
  end
end
