require_relative 'helper'
require 'inspector'

class TestInspector < Test::Unit::TestCase
  def test_empty_message_text
    assert_equal 'scene is empty — add an object first', Inspector::EMPTY_MESSAGE
  end

  def test_unavailable_message_text
    assert_equal 'inspector unavailable — enable chrome://flags/#prompt-api-for-gemini-nano and reload', Inspector::UNAVAILABLE_MESSAGE
  end
end
