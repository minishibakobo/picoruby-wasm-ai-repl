# Entry point. Wires up button handlers and key bindings, then installs
# Playground defaults so the user can immediately use Lib.cube etc.
#
# Plan supplied lambda-literal callbacks (`->(e) { ... }`) but PicoRuby:wasm
# rejects ->; we use addEventListener with do/end blocks instead (the v0
# pattern that is known to bridge correctly).

require 'js'

document = JS.global[:document]

document.getElementById("btn-observe").addEventListener("click") do |_e|
  Repl::Observer.observe
end

document.getElementById("btn-load").addEventListener("click") do |_e|
  document.getElementById("file-input").click
end

document.getElementById("btn-download").addEventListener("click") do |_e|
  Repl::Persistence.download
end

document.getElementById("btn-reset").addEventListener("click") do |_e|
  JS.global.aireplResetScene
  document.getElementById("output")[:innerHTML] = ""
end

document.getElementById("file-input").addEventListener("change") do |e|
  files = e[:target][:files]
  if files[:length].to_i > 0
    JS.global.aireplLoadFile(files[0]).await
  end
end

document.getElementById("editor").addEventListener("keydown") do |e|
  key = e[:key].to_s
  shift = e[:shiftKey] == true
  meta_or_ctrl = (e[:metaKey] == true) || (e[:ctrlKey] == true)
  if key == "Enter" && shift && meta_or_ctrl
    e.preventDefault
    AIFlow.complete_then_run
  elsif key == "Escape"
    AIFlow.reset_session
  end
end

# Playground defaults
Playground::ThreeDefaults.install

# Mark UI ready (preloader fades, status flips to green)
preloader = document.getElementById("preloader")
preloader[:className] = "hidden" if preloader

status = document.getElementById("status")
if status
  status[:textContent] = "ready"
  status[:className] = "ready"
end
