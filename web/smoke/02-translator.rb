# Smoke 02: ChromeAI::Translator round-trip
# Expected output (visual check via Repl::Output):
#   smoke 02: ja->en "こんにちは" -> "Hello" (or similar English)
#   smoke 02: PASS

t = ChromeAI::Translator.create(sourceLanguage: "ja", targetLanguage: "en")
result = t.translate("こんにちは")
Repl::Output.log("smoke 02: ja->en \"こんにちは\" -> \"#{result}\"")
if result.length > 0 && result != "こんにちは"
  Repl::Output.log("smoke 02: PASS")
else
  Repl::Output.log("smoke 02: FAIL (got #{result.inspect})")
end
t.destroy
