#!/usr/bin/env ruby
# Local dev server for picoruby-wasm-ai-repl
# Usage: ruby web/server.rb [port]

require 'webrick'

port = (ENV['PORT'] || ARGV[0] || 8000).to_i
root = File.expand_path(File.dirname(__FILE__))

WEBrick::HTTPUtils::DefaultMimeTypes['wasm'] = 'application/wasm'
WEBrick::HTTPUtils::DefaultMimeTypes['mjs']  = 'text/javascript'

server = WEBrick::HTTPServer.new(
  Port: port,
  DocumentRoot: root,
  Logger: WEBrick::Log.new($stdout, WEBrick::Log::INFO),
  AccessLog: [[$stdout, WEBrick::AccessLog::COMBINED_LOG_FORMAT]]
)

trap('INT')  { server.shutdown }
trap('TERM') { server.shutdown }

puts "Server: http://localhost:#{port}/"
puts "Document root: #{root}"
server.start
