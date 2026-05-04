module Inspector
  EMPTY_MESSAGE = 'scene is empty — add an object first'
  UNAVAILABLE_MESSAGE = 'inspector unavailable — enable chrome://flags/#prompt-api-for-gemini-nano and reload'
  SYSTEM_PROMPT =
    "ALWAYS describe the given scene snapshot in 2-3 plain English sentences.\n" +
    "ALWAYS report the count of meshes first, then their colors, then notable positions or scales.\n" +
    "ALWAYS write in plain English, no markdown, no code, no JSON in the output.\n" +
    "ALWAYS treat empty input as a non-event and reply briefly."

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
end
