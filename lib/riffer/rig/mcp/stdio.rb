# frozen_string_literal: true

require 'mcp'
require 'timeout'

class Riffer::Rig::Mcp::Stdio
  class NotExecutableError < StandardError; end

  # The gem's transport takes no working directory, so a shell enters it and then becomes the server:
  # https://github.com/modelcontextprotocol/ruby-sdk/blob/v1.15.0/lib/mcp/client/stdio.rb#L201
  EXEC_IN_DIRECTORY = 'cd "$1" && shift && exec "$@"'

  # @rbs @command: String
  # @rbs @cwd: String
  # @rbs @path: String
  # @rbs @start_seconds: Numeric
  # @rbs @transport: Riffer::Rig::Mcp::Stdio::_Transport

  # @rbs command: String
  # @rbs args: Array[String]
  # @rbs env: Hash[String, String]
  # @rbs cwd: String
  # @rbs path: String
  # @rbs start_seconds: Numeric
  # @rbs return: void
  def initialize(command:, args:, env:, cwd:, path: Riffer::Rig::Env.new['PATH'].to_s, start_seconds: 30)
    @command = command
    @cwd = cwd
    @path = env.fetch('PATH', path)
    @start_seconds = start_seconds
    @transport = MCP::Client::Stdio.new(
      command: '/bin/sh', args: ['-c', EXEC_IN_DIRECTORY, 'sh', cwd, command, *args], env: env
    )
  end

  # @rbs name: String
  # @rbs return: Array[singleton(Riffer::Tool)]
  def tools(name)
    raise NotExecutableError, "#{@command} is not an executable command" unless executable?

    client = MCP::Client.new(transport: @transport)
    tools = nil #: Array[singleton(Riffer::Tool)]?
    begin
      definitions = Timeout.timeout(@start_seconds, nil, "it did not answer within #{@start_seconds} seconds") do
        client.connect(client_info: { name: Riffer::Rig::Runtime::DEFAULT_NAME, version: Riffer::Rig::VERSION })
        client.tools
      end
      tools = Riffer::Rig::Mcp::Tools.build(name, client, definitions)
    ensure
      close unless tools
    end
  end

  # @rbs return: void
  def close
    @transport.close
  end

  private

  # @rbs return: bool
  def executable?
    in_path = @path.split(File::PATH_SEPARATOR).map { |directory| File.join(directory, @command) }
    files = @command.include?(File::SEPARATOR) ? [@command] : in_path
    files.any? { |file| File.executable?(File.expand_path(file, @cwd)) }
  end
end
