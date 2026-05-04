# L4: Playground content. v1 ships the three.js Lib helper as a starting
# point. Users can redefine Lib at runtime; this is just the boot default.

module Playground
  module ThreeDefaults
    def self.install
      script = <<~RUBY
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
      RUBY
      Repl::Runner.run_string(script)
    end
  end
end
