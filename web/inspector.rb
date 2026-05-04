# Inspector module — pure-Ruby helpers for the v2.3 memory inspector.
# Constants and class methods used by App.handle_inspect to build prompts,
# serialize scene snapshots, and report status messages. JS-free; runs under
# both PicoRuby:wasm (in browser) and MRI (under test-unit for unit tests).
module Inspector
  EMPTY_MESSAGE = 'scene is empty — add an object first'
  UNAVAILABLE_MESSAGE = 'inspector unavailable — enable chrome://flags/#prompt-api-for-gemini-nano and reload'

  SYSTEM_PROMPT =
    "ALWAYS describe the given scene snapshot in 2-3 plain English sentences.\n" +
    "ALWAYS report the count of meshes first, then their colors, then notable positions or scales.\n" +
    "ALWAYS write in plain English, no markdown, no code, no JSON in the output.\n" +
    "ALWAYS treat empty input as a non-event and reply briefly."

  FEW_SHOT = [
    { role: 'user', content: '[]' },
    { role: 'assistant', content: 'The scene is empty. Nothing has been added yet.' },
    { role: 'user', content: '[{"type":"cube","color":"#ff3333","position":[0,0,0],"scale":[1,1,1]}]' },
    { role: 'assistant', content: 'There is a single red cube at the origin with default scale. It is the only object in the scene.' },
    { role: 'user', content: '[{"type":"cube","color":"#ff0000","position":[-1.5,0,0],"scale":[1,1,1]},{"type":"cube","color":"#00ff00","position":[0,0,0],"scale":[1,1,1]},{"type":"cube","color":"#0000ff","position":[1.5,0,0],"scale":[1,1,1]}]' },
    { role: 'assistant', content: 'Three cubes in red, green, and blue are arranged in a horizontal row along the X axis at the same Y/Z. They have default scale.' }
  ]

  def self.initial_prompts
    result = [{ role: 'system', content: SYSTEM_PROMPT }]
    FEW_SHOT.each { |entry| result.push(entry) }
    result
  end

  def self.color_to_hex(int_value)
    hex = int_value.to_s(16)
    while hex.length < 6
      hex = '0' + hex
    end
    '#' + hex
  end

  def self.mesh_hash(type_str, color_int, px, py, pz, sx, sy, sz)
    {
      type: type_str,
      color: color_to_hex(color_int),
      position: [px, py, pz],
      scale: [sx, sy, sz]
    }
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
