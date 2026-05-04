# Smoke 04: Playground three.js — verifies cube and sphere creation.
# Visual check: red cube + blue sphere appear in scene.

before = JS.global[:animatedObjects][:length].to_i
Lib.cube(0xff0000)
Lib.sphere(0x0066ff)
after = JS.global[:animatedObjects][:length].to_i
Repl::Output.log("smoke 04: animatedObjects #{before} -> #{after}")
if after - before == 2
  Repl::Output.log("smoke 04: PASS")
else
  Repl::Output.log("smoke 04: FAIL")
end
