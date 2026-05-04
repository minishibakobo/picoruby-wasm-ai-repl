# Inspector module — pure-Ruby helpers for the generic memory inspector.
# Domain-agnostic: the walker introspects any value (Ruby Hash/Array/object,
# JS::Object) up to a user-specified depth. The AI prompt is generic and
# expects the user to supply optional context (in any language) per call.
# Runs under both PicoRuby:wasm (in browser) and MRI (under test-unit).
module Inspector
  EMPTY_MESSAGE = 'nothing to inspect — type an expression or open a non-empty scene'
  UNAVAILABLE_MESSAGE = 'inspector unavailable — enable chrome://flags/#prompt-api-for-gemini-nano and reload'

  TRUNCATED_MARKER = '...'

  SYSTEM_PROMPT =
    "ALWAYS describe the given JSON dump in 1-3 plain sentences.\n" +
    "ALWAYS state the shape (count, types, structure) before discussing content.\n" +
    "ALWAYS treat any user-supplied context above the dump as the authoritative description of what the dump represents.\n" +
    "ALWAYS reply in the same language as the user-supplied context, or in English if no context is given.\n" +
    "ALWAYS use Japanese for the entire reply when the user-supplied context contains Japanese characters.\n" +
    "ALWAYS treat unfamiliar shapes as opaque structured data and describe what is observable."

  FEW_SHOT = [
    { role: 'user', content: '{"x":1,"y":2,"z":3}' },
    { role: 'assistant', content: 'An object with three numeric properties named x, y, and z, holding the values 1, 2, and 3.' },
    { role: 'user', content: '[{"name":"a","n":1},{"name":"b","n":2}]' },
    { role: 'assistant', content: 'A list of two objects, each holding a string name and a numeric value n.' },
    { role: 'user', content: 'null' },
    { role: 'assistant', content: 'A null value.' },
    { role: 'user', content: "これは座標を表します。\n\n{\"x\":1,\"y\":2,\"z\":3}" },
    { role: 'assistant', content: '3 つの数値プロパティ x、y、z を持つオブジェクトで、それぞれ 1、2、3 を保持しています。座標として解釈できます。' }
  ]

  def self.initial_prompts
    result = [{ role: 'system', content: SYSTEM_PROMPT }]
    FEW_SHOT.each { |entry| result.push(entry) }
    result
  end

  def self.build_user_message(json_str, context)
    if context.nil? || context.length == 0
      json_str
    else
      context + "\n\n" + json_str
    end
  end

  # Universal walker. Returns a JSON-encodable value (nil/bool/Integer/Float/
  # String/Array/Hash with string keys) describing `value` up to `depth` levels.
  # At depth 0, non-primitives are replaced with TRUNCATED_MARKER ('...').
  def self.dump(value, depth)
    if value.nil?
      nil
    elsif value == true || value == false
      value
    elsif value.is_a?(Integer) || value.is_a?(Float)
      value
    elsif value.is_a?(String)
      value
    elsif depth <= 0
      TRUNCATED_MARKER
    elsif value.is_a?(Array)
      value.map { |v| dump(v, depth - 1) }
    elsif value.is_a?(Hash)
      h = {}
      value.each { |k, v| h[k.to_s] = dump(v, depth - 1) }
      h
    elsif value.class.to_s == 'JS::Object'
      dump_js_object(value, depth)
    else
      dump_ruby_object(value, depth)
    end
  end

  def self.dump_js_object(value, depth)
    keys = JS.global[:Object].keys(value)
    h = { '_class' => 'JS::Object' }
    n = keys[:length].to_i
    i = 0
    while i < n
      k = keys[i].to_s
      h[k] = dump(value[k.to_sym], depth - 1)
      i = i + 1
    end
    h
  end

  def self.dump_ruby_object(value, depth)
    h = { '_class' => value.class.to_s }
    value.instance_variables.each do |iv|
      key = iv.to_s
      if key.length > 0 && key[0] == '@'
        key = key[1, key.length - 1]
      end
      h[key] = dump(value.instance_variable_get(iv), depth - 1)
    end
    h
  end

  def self.encode_json(value)
    if value.nil?
      'null'
    elsif value == true
      'true'
    elsif value == false
      'false'
    elsif value.is_a?(Integer) || value.is_a?(Float)
      value.to_s
    elsif value.is_a?(String)
      escaped = value.gsub('\\', '\\\\\\\\').gsub('"', '\\"')
      '"' + escaped + '"'
    elsif value.is_a?(Array)
      '[' + value.map { |v| encode_json(v) }.join(',') + ']'
    elsif value.is_a?(Hash)
      pairs = value.map { |k, v| '"' + k.to_s + '":' + encode_json(v) }
      '{' + pairs.join(',') + '}'
    else
      raise ArgumentError, 'unsupported type: ' + value.class.to_s
    end
  end
end
