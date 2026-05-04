require_relative 'helper'
require 'inspector'

class TestInspector < Test::Unit::TestCase
  def test_empty_message_text
    assert_equal 'scene is empty — add an object first', Inspector::EMPTY_MESSAGE
  end

  def test_unavailable_message_text
    assert_equal 'inspector unavailable — enable chrome://flags/#prompt-api-for-gemini-nano and reload', Inspector::UNAVAILABLE_MESSAGE
  end

  def test_encode_json_nil
    assert_equal 'null', Inspector.encode_json(nil)
  end

  def test_encode_json_true
    assert_equal 'true', Inspector.encode_json(true)
  end

  def test_encode_json_false
    assert_equal 'false', Inspector.encode_json(false)
  end

  def test_encode_json_integer
    assert_equal '42', Inspector.encode_json(42)
    assert_equal '-7', Inspector.encode_json(-7)
    assert_equal '0', Inspector.encode_json(0)
  end

  def test_encode_json_float
    assert_equal '1.5', Inspector.encode_json(1.5)
    assert_equal '0.0', Inspector.encode_json(0.0)
  end
end
