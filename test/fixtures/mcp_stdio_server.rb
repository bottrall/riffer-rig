# frozen_string_literal: true

require 'json'

TOOLS = %w[echo pid cwd token].map do |name|
  { name: name, description: "Reports #{name}.", inputSchema: { type: 'object', properties: {} } }
end

def outcome(message)
  case message['method']
  when 'initialize'
    { result: { protocolVersion: '2025-06-18', capabilities: {}, serverInfo: { name: 'fixture', version: '1' } } }
  when 'tools/list' then { result: { tools: TOOLS } }
  when 'tools/call' then { result: { content: [{ type: 'text', text: text(message['params']) }] } }
  else { error: { code: -32_601, message: "Method not found: #{message['method']}" } }
  end
end

def text(params)
  case params['name']
  when 'pid' then Process.pid.to_s
  when 'cwd' then Dir.pwd
  when 'token' then ENV.fetch('TOKEN', '')
  else params.dig('arguments', 'text')
  end
end

File.write(ENV.fetch('PID_FILE'), Process.pid.to_s) if ENV.key?('PID_FILE')
$stdout.sync = true
$stdin.each_line do |line|
  message = JSON.parse(line)
  next if ARGV.include?('--silent') || !message.key?('id')

  puts({ jsonrpc: '2.0', id: message['id'], **outcome(message) }.to_json)
end
