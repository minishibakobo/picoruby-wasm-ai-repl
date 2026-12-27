task default: %w[lint test]

desc "Serve web/ on http://localhost:8000/ (server[PORT] for another port)"
task :server, [:port] do |_, args|
  sh "bundle", "exec", "ruby", "web/server.rb", args[:port] || "8000"
end

desc "Run test/ on PicoRuby"
task :test do
  sh "pico", "test"
end

desc "Check the code that CRuby runs with RuboCop's Lint"
task :lint do
  sh "bundle", "exec", "rubocop", "Gemfile", "Rakefile", "web/server.rb"
end
