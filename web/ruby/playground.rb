# L4: Playground content. v1 ships the three.js Lib helper as a starting
# point. Users can redefine Lib at runtime; this is just the boot default.
#
# Plan called for Repl::Runner.run_string(SCRIPT) to inject Lib via a child
# task. Inside the boot task, a nested picorb_create_task queues a task
# that never gets a chance to run before subsequent editor tasks look up
# Lib (boundary-notes 2026-05-04 nested-task entry). Defining the class
# inline in this file works because the entire L1-L4 + boot.rb bundle is
# loaded as one task wrapped in `class Object`, so Lib is registered as
# Object::Lib and visible to later editor tasks.

class Lib
  T = JS.global[:THREE]
  S = JS.global[:scene]
  A = JS.global[:animatedObjects]

  def self.cube(color)
    g = T[:BoxGeometry].new(1, 1, 1)
    m = T[:MeshStandardMaterial].new(JS::Bridge.to_js({color: color}))
    mesh = T[:Mesh].new(g, m); S.add(mesh); A.push(mesh); mesh
  end

  def self.sphere(color)
    g = T[:SphereGeometry].new(0.7, 16, 16)
    m = T[:MeshStandardMaterial].new(JS::Bridge.to_js({color: color}))
    mesh = T[:Mesh].new(g, m); S.add(mesh); A.push(mesh); mesh
  end
end

module Playground
  module ThreeDefaults
    # Retained for the boot.rb call site even though the install is now
    # achieved by loading playground.rb itself. Keep as no-op for now.
    def self.install
      nil
    end
  end
end
