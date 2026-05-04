class ChromeAILanguageModelTest < TestKit::Test
  def test_module_is_defined
    assert(Object.const_defined?(:ChromeAI))
    assert(ChromeAI.const_defined?(:LanguageModel))
  end

  def test_class_responds_to_create
    assert(ChromeAI::LanguageModel.respond_to?(:create))
  end

  def test_session_class_exists
    assert(ChromeAI::LanguageModel.const_defined?(:Session))
    expected = [:prompt, :prompt_streaming, :destroy]
    actual = ChromeAI::LanguageModel::Session.instance_methods
    expected.each do |m|
      assert(actual.include?(m), "Session should define ##{m}, got: #{actual.inspect}")
    end
  end
end

class ChromeAITranslatorTest < TestKit::Test
  def test_class_is_defined
    assert(ChromeAI.const_defined?(:Translator))
  end

  def test_class_responds_to_create
    assert(ChromeAI::Translator.respond_to?(:create))
  end

  def test_session_translates_method_exists
    assert(ChromeAI::Translator::Session.instance_methods.include?(:translate))
  end
end

class ChromeAISummarizerTest < TestKit::Test
  def test_class_is_defined
    assert(ChromeAI.const_defined?(:Summarizer))
  end

  def test_class_responds_to_create
    assert(ChromeAI::Summarizer.respond_to?(:create))
  end

  def test_session_summarize_method_exists
    assert(ChromeAI::Summarizer::Session.instance_methods.include?(:summarize))
  end
end
