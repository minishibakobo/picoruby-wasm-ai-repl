# Smoke 05: Persistence format/parse symmetry
# Expected: round-trip preserves run boundaries.

original_runs = ["Lib.cube(0x111111)", "Lib.sphere(0x222222)\nLib.cube(0x333333)"]
text = Repl::Persistence.format(original_runs)
parsed = Repl::Persistence.parse(text)
Repl::Output.log("smoke 05: input #{original_runs.length} runs, parsed #{parsed.length} runs")
ok = parsed.length == original_runs.length &&
     parsed[0].include?("Lib.cube(0x111111)") &&
     parsed[1].include?("Lib.sphere(0x222222)") &&
     parsed[1].include?("Lib.cube(0x333333)")
Repl::Output.log(ok ? "smoke 05: PASS" : "smoke 05: FAIL")
