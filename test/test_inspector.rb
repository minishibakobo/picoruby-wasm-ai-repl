require_relative 'helper'
require 'inspector'

class TestInspector < Test::Unit::TestCase
  # ------------------------------------------------------------
  # Status messages
  # ------------------------------------------------------------

  def test_empty_message_text
    assert_equal 'nothing to inspect — type an expression or open a non-empty scene', Inspector::EMPTY_MESSAGE
  end

  def test_unavailable_message_text
    assert_equal 'inspector unavailable — enable chrome://flags/#prompt-api-for-gemini-nano and reload', Inspector::UNAVAILABLE_MESSAGE
  end

  # ------------------------------------------------------------
  # encode_json — generic, kept from v2.3
  # ------------------------------------------------------------

  def test_encode_json_nil; assert_equal 'null', Inspector.encode_json(nil); end
  def test_encode_json_true; assert_equal 'true', Inspector.encode_json(true); end
  def test_encode_json_false; assert_equal 'false', Inspector.encode_json(false); end
  def test_encode_json_integer; assert_equal '42', Inspector.encode_json(42); end
  def test_encode_json_float; assert_equal '1.5', Inspector.encode_json(1.5); end
  def test_encode_json_simple_string; assert_equal '"hello"', Inspector.encode_json('hello'); end
  def test_encode_json_empty_array; assert_equal '[]', Inspector.encode_json([]); end
  def test_encode_json_empty_hash; assert_equal '{}', Inspector.encode_json({}); end
  def test_encode_json_array_of_integers; assert_equal '[1,2,3]', Inspector.encode_json([1, 2, 3]); end
  def test_encode_json_hash_string_keys; assert_equal '{"a":1}', Inspector.encode_json({ 'a' => 1 }); end
  def test_encode_json_hash_symbol_keys; assert_equal '{"a":1}', Inspector.encode_json({ a: 1 }); end

  # ------------------------------------------------------------
  # dump — universal walker
  # ------------------------------------------------------------

  def test_dump_nil_passes_through
    assert_nil Inspector.dump(nil, 3)
  end

  def test_dump_primitives_pass_through
    assert_equal true, Inspector.dump(true, 3)
    assert_equal false, Inspector.dump(false, 3)
    assert_equal 42, Inspector.dump(42, 3)
    assert_equal 1.5, Inspector.dump(1.5, 3)
    assert_equal 'hello', Inspector.dump('hello', 3)
  end

  def test_dump_array_recurses
    assert_equal [1, 2, [3, 4]], Inspector.dump([1, 2, [3, 4]], 3)
  end

  def test_dump_hash_stringifies_keys_and_recurses
    result = Inspector.dump({ a: 1, b: { c: 2 } }, 3)
    assert_equal({ 'a' => 1, 'b' => { 'c' => 2 } }, result)
  end

  def test_dump_truncates_at_depth_zero_for_non_primitive
    assert_equal '...', Inspector.dump([1, 2, 3], 0)
    assert_equal '...', Inspector.dump({ a: 1 }, 0)
  end

  def test_dump_primitives_pass_through_even_at_depth_zero
    assert_equal 42, Inspector.dump(42, 0)
    assert_equal 'hello', Inspector.dump('hello', 0)
    assert_nil Inspector.dump(nil, 0)
  end

  def test_dump_decrements_depth_on_recursion
    # depth=1 means top-level recursed once: array elements at depth 0 truncated
    result = Inspector.dump([[1, 2], [3, 4]], 1)
    assert_equal ['...', '...'], result
  end

  def test_dump_handles_deeper_at_depth_2
    result = Inspector.dump([[1, 2], [3, 4]], 2)
    assert_equal [[1, 2], [3, 4]], result
  end

  # Ruby object with instance variables
  class Sample
    def initialize(x, y)
      @x = x
      @y = y
    end
  end

  def test_dump_ruby_object_uses_instance_variables
    s = Sample.new(10, 20)
    result = Inspector.dump(s, 3)
    assert_equal 'TestInspector::Sample', result['_class']
    assert_equal 10, result['x']
    assert_equal 20, result['y']
  end

  def test_dump_ruby_object_truncates_at_depth_zero
    s = Sample.new(10, 20)
    assert_equal '...', Inspector.dump(s, 0)
  end

  # ------------------------------------------------------------
  # SYSTEM_PROMPT — generic, language-agnostic
  # ------------------------------------------------------------

  def test_system_prompt_uses_positive_imperatives_only
    Inspector::SYSTEM_PROMPT.split("\n").reject { |l| l.strip.length == 0 }.each do |line|
      assert_match(/^ALWAYS /, line, "rule must start with ALWAYS: '#{line}'")
    end
  end

  def test_system_prompt_mentions_shape
    assert_match(/shape|count|types/, Inspector::SYSTEM_PROMPT)
  end

  def test_system_prompt_mentions_language_matching
    assert_match(/same language|user.+context|context.+language/i, Inspector::SYSTEM_PROMPT)
  end

  def test_system_prompt_no_domain_specific_words
    bad_words = ['mesh', 'cube', 'sphere', 'scene', 'three\.js', 'color']
    bad_words.each do |w|
      assert_no_match(/#{w}/i, Inspector::SYSTEM_PROMPT, "system prompt must not mention '#{w}'")
    end
  end

  # ------------------------------------------------------------
  # FEW_SHOT — generic examples, no domain-specific content
  # ------------------------------------------------------------

  def test_few_shot_has_pairs
    assert_operator Inspector::FEW_SHOT.length, :>=, 4   # at least 2 pairs
    assert_equal 0, Inspector::FEW_SHOT.length % 2       # even count
  end

  def test_few_shot_alternates_user_assistant
    Inspector::FEW_SHOT.each_with_index do |entry, i|
      expected_role = (i % 2 == 0) ? 'user' : 'assistant'
      assert_equal expected_role, entry[:role], "entry #{i} role"
    end
  end

  def test_few_shot_no_domain_specific_words
    bad_words = ['mesh', 'cube', 'sphere', 'three\.js']
    Inspector::FEW_SHOT.each do |entry|
      bad_words.each do |w|
        assert_no_match(/#{w}/i, entry[:content], "few-shot must not mention '#{w}': #{entry[:content]}")
      end
    end
  end

  # ------------------------------------------------------------
  # initial_prompts — composes system + few-shot
  # ------------------------------------------------------------

  def test_initial_prompts_starts_with_system_role
    arr = Inspector.initial_prompts
    assert_equal 'system', arr[0][:role]
    assert_equal Inspector::SYSTEM_PROMPT, arr[0][:content]
  end

  def test_initial_prompts_appends_few_shot_after_system
    arr = Inspector.initial_prompts
    assert_equal 1 + Inspector::FEW_SHOT.length, arr.length
    Inspector::FEW_SHOT.each_with_index do |entry, i|
      assert_equal entry[:role], arr[i + 1][:role]
      assert_equal entry[:content], arr[i + 1][:content]
    end
  end

  # ------------------------------------------------------------
  # build_user_message — composes runtime prompt with optional context
  # ------------------------------------------------------------

  def test_build_user_message_with_no_context
    json = '{"x":1}'
    assert_equal json, Inspector.build_user_message(json, nil)
    assert_equal json, Inspector.build_user_message(json, '')
  end

  def test_build_user_message_with_context_prepends_it
    json = '{"x":1}'
    ctx = 'これは three.js scene の mesh 配列です'
    msg = Inspector.build_user_message(json, ctx)
    assert_match(/three\.js/, msg)
    assert_match(/\{"x":1\}/, msg)
    # context appears before the JSON dump
    assert_operator msg.index(ctx), :<, msg.index(json)
  end
end
