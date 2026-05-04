# Smoke 01: ChromeAI::LanguageModel basic + streaming
# Expected: non-empty replies; streaming yields >=1 chunk.

s = ChromeAI::LanguageModel.create
result = s.prompt("Reply with the single word: PASS")
Repl::Output.log("smoke 01a: prompt -> #{result.inspect}")
if result.upcase.include?("PASS")
  Repl::Output.log("smoke 01a: PASS")
else
  Repl::Output.log("smoke 01a: FAIL")
end

chunks = 0
s.prompt_streaming("Count: 1, 2, 3.") { |_c| chunks += 1 }
Repl::Output.log("smoke 01b: chunks=#{chunks}")
if chunks > 0
  Repl::Output.log("smoke 01b: PASS")
else
  Repl::Output.log("smoke 01b: FAIL")
end
s.destroy
