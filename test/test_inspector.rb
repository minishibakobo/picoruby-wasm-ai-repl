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

  def test_encode_json_simple_string
    assert_equal '"hello"', Inspector.encode_json('hello')
  end

  def test_encode_json_string_with_quote
    assert_equal '"a\"b"', Inspector.encode_json('a"b')
  end

  def test_encode_json_string_with_backslash
    assert_equal '"a\\\\b"', Inspector.encode_json('a\\b')
  end

  def test_encode_json_empty_string
    assert_equal '""', Inspector.encode_json('')
  end

  def test_encode_json_empty_array
    assert_equal '[]', Inspector.encode_json([])
  end

  def test_encode_json_array_of_integers
    assert_equal '[1,2,3]', Inspector.encode_json([1, 2, 3])
  end

  def test_encode_json_array_mixed
    assert_equal '[1,"a",null,true]', Inspector.encode_json([1, 'a', nil, true])
  end

  def test_encode_json_nested_array
    assert_equal '[[1,2],[3,4]]', Inspector.encode_json([[1, 2], [3, 4]])
  end

  def test_encode_json_empty_hash
    assert_equal '{}', Inspector.encode_json({})
  end

  def test_encode_json_hash_string_keys
    assert_equal '{"a":1}', Inspector.encode_json({ 'a' => 1 })
  end

  def test_encode_json_hash_symbol_keys
    assert_equal '{"a":1}', Inspector.encode_json({ a: 1 })
  end

  def test_encode_json_hash_multiple_keys
    result = Inspector.encode_json({ name: 'cube', count: 3 })
    assert_equal '{"name":"cube","count":3}', result
  end

  def test_encode_json_nested_hash_in_array
    input = [{ type: 'cube', color: '#ff3333', position: [0, 0, 0] }]
    expected = '[{"type":"cube","color":"#ff3333","position":[0,0,0]}]'
    assert_equal expected, Inspector.encode_json(input)
  end

  def test_color_to_hex_red
    assert_equal '#ff3333', Inspector.color_to_hex(0xff3333)
  end

  def test_color_to_hex_white
    assert_equal '#ffffff', Inspector.color_to_hex(0xffffff)
  end

  def test_color_to_hex_black
    assert_equal '#000000', Inspector.color_to_hex(0x000000)
  end

  def test_color_to_hex_pads_short_value
    assert_equal '#0000ff', Inspector.color_to_hex(0x0000ff)
    assert_equal '#000010', Inspector.color_to_hex(16)
  end

  def test_mesh_hash_cube_at_origin
    h = Inspector.mesh_hash('cube', 0xff3333, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0)
    assert_equal 'cube', h[:type]
    assert_equal '#ff3333', h[:color]
    assert_equal [0.0, 0.0, 0.0], h[:position]
    assert_equal [1.0, 1.0, 1.0], h[:scale]
  end

  def test_mesh_hash_sphere_offset
    h = Inspector.mesh_hash('sphere', 0x3366ff, 1.5, -0.5, 0.0, 2.0, 2.0, 2.0)
    assert_equal 'sphere', h[:type]
    assert_equal '#3366ff', h[:color]
    assert_equal [1.5, -0.5, 0.0], h[:position]
    assert_equal [2.0, 2.0, 2.0], h[:scale]
  end

  def test_mesh_hash_serializes_to_expected_json
    h = Inspector.mesh_hash('cube', 0xff3333, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0)
    expected = '{"type":"cube","color":"#ff3333","position":[0.0,0.0,0.0],"scale":[1.0,1.0,1.0]}'
    assert_equal expected, Inspector.encode_json(h)
  end

  def test_system_prompt_uses_positive_imperatives_only
    p = Inspector::SYSTEM_PROMPT
    p.split("\n").reject { |l| l.strip.length == 0 }.each do |line|
      assert_match(/^ALWAYS /, line, "rule must start with ALWAYS: '#{line}'")
    end
  end

  def test_system_prompt_mentions_2_to_3_sentences
    assert_match(/2-3/, Inspector::SYSTEM_PROMPT)
  end

  def test_system_prompt_mentions_count_first
    assert_match(/count of meshes first/, Inspector::SYSTEM_PROMPT)
  end

  def test_system_prompt_forbids_markdown_via_positive
    assert_match(/no markdown/, Inspector::SYSTEM_PROMPT)
  end

  def test_few_shot_has_3_pairs
    assert_equal 6, Inspector::FEW_SHOT.length
  end

  def test_few_shot_alternates_user_assistant
    Inspector::FEW_SHOT.each_with_index do |entry, i|
      expected_role = (i % 2 == 0) ? 'user' : 'assistant'
      assert_equal expected_role, entry[:role], "entry #{i} role"
    end
  end

  def test_few_shot_first_pair_is_empty_scene
    assert_equal '[]', Inspector::FEW_SHOT[0][:content]
    assert_match(/empty/i, Inspector::FEW_SHOT[1][:content])
  end

  def test_few_shot_second_pair_is_single_red_cube
    user_content = Inspector::FEW_SHOT[2][:content]
    assert_match(/cube/, user_content)
    assert_match(/#ff3333/, user_content)
    assistant_content = Inspector::FEW_SHOT[3][:content]
    assert_match(/red cube/i, assistant_content)
  end

  def test_few_shot_third_pair_is_three_colored_cubes
    user_content = Inspector::FEW_SHOT[4][:content]
    assert_match(/#ff0000/, user_content)
    assert_match(/#00ff00/, user_content)
    assert_match(/#0000ff/, user_content)
    assistant_content = Inspector::FEW_SHOT[5][:content]
    assert_match(/three/i, assistant_content)
  end

  def test_initial_prompts_first_entry_is_system
    arr = Inspector.initial_prompts
    assert_equal 'system', arr[0][:role]
    assert_equal Inspector::SYSTEM_PROMPT, arr[0][:content]
  end

  def test_initial_prompts_total_length_is_seven
    assert_equal 7, Inspector.initial_prompts.length
  end

  def test_initial_prompts_few_shot_after_system
    arr = Inspector.initial_prompts
    Inspector::FEW_SHOT.each_with_index do |entry, i|
      assert_equal entry[:role], arr[i + 1][:role]
      assert_equal entry[:content], arr[i + 1][:content]
    end
  end
end
