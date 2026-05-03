desc 'Start local dev server (default port 8000)'
task :server, [:port] do |_t, args|
  port = args[:port] || '8000'
  ENV['PORT'] = port
  load File.expand_path('web/server.rb', __dir__)
end

task default: :server
