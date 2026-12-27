desc 'Start local dev server (default port 8000)'
task :server, [:port] do |_t, args|
  port = args[:port] || '8000'
  ENV['PORT'] = port
  ruby File.expand_path('web/server.rb', __dir__), port
end

require 'rake/testtask'

Rake::TestTask.new(:test) do |t|
  t.libs << 'test'
  t.libs << 'web'
  t.test_files = FileList['test/test_*.rb']
  t.verbose = true
end

task default: :test
