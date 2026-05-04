# Smoke 03: ChromeAI::Summarizer
# Expected: a summary string of nonzero length, different from input.

source = "Ruby is a dynamic, interpreted, reflective, object-oriented, general-purpose programming language. " \
         "It was designed in the mid-1990s by Yukihiro Matsumoto. Ruby is known for its expressive syntax. " \
         "PicoRuby is a compact implementation targeting microcontrollers and WebAssembly."
s = ChromeAI::Summarizer.create(type: "key-points", length: "short")
result = s.summarize(source)
Repl::Output.log("smoke 03: source len=#{source.length}, summary len=#{result.length}")
Repl::Output.log("smoke 03: summary -> #{result}")
if result.length > 0 && result != source
  Repl::Output.log("smoke 03: PASS")
else
  Repl::Output.log("smoke 03: FAIL")
end
s.destroy
