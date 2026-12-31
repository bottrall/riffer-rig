# frozen_string_literal: true

require 'uri'

class Riffer::Rig::Runtime::McpRegistrar
  # @rbs @client: Riffer::Rig::Mcp::_Client
  # @rbs @stdio: singleton(Riffer::Rig::Mcp::Stdio)
  # @rbs @cwd: String
  # @rbs @host: Riffer::Rig::Hosts::_Host
  # @rbs @env: Riffer::Rig::Env
  # @rbs @auth_path: String
  # @rbs @servers: Hash[String, Riffer::Rig::Mcp::Server]
  # @rbs @replaced: Array[Riffer::Rig::Mcp::Server]

  # @rbs client: Riffer::Rig::Mcp::_Client
  # @rbs cwd: String
  # @rbs host: Riffer::Rig::Hosts::_Host
  # @rbs env: Riffer::Rig::Env
  # @rbs auth_path: String
  # @rbs stdio: singleton(Riffer::Rig::Mcp::Stdio)
  # @rbs return: void
  def initialize(client:, cwd:, host:, env:, auth_path:, stdio: Riffer::Rig::Mcp::Stdio)
    @client = client
    @stdio = stdio
    @cwd = cwd
    @host = host
    @env = env
    @auth_path = auth_path
    @servers = {}
    @replaced = []
  end

  # @rbs declarations: Hash[String, Riffer::Rig::Mcp::Declaration]
  # @rbs &: (Hash[String, Riffer::Rig::Mcp::Server]) -> void
  # @rbs return: void
  def register(declarations)
    servers = {} #: Hash[String, Riffer::Rig::Mcp::Server]
    begin
      declarations.each do |name, declaration|
        server = connect(name, declaration)
        servers[name] = server if server
      end
      yield servers
      @replaced += @servers.values - servers.values
      @servers = servers
    ensure
      stop(servers.values - @servers.values)
    end
  end

  # @rbs return: void
  def stop_replaced
    stop(@replaced)
    @replaced = []
  end

  # @rbs return: void
  def close
    stop(@replaced + @servers.values)
  end

  private

  # @rbs name: String
  # @rbs declaration: Riffer::Rig::Mcp::Declaration
  # @rbs return: Riffer::Rig::Mcp::Server?
  def connect(name, declaration)
    resolved = resolve(name, declaration)
    return unless resolved

    live = @servers[name]
    live && live.declaration == resolved ? live : register_server(name, resolved)
  end

  # @rbs servers: Array[Riffer::Rig::Mcp::Server]
  # @rbs return: void
  def stop(servers)
    servers.each { |server| server.process&.close }
  end

  # @rbs name: String
  # @rbs declaration: Riffer::Rig::Mcp::Declaration
  # @rbs return: Riffer::Rig::Mcp::Declaration?
  def resolve(name, declaration)
    return declaration if declaration.auth.empty?

    values = Riffer::Rig::Mcp::Auth.resolve(name, declaration.auth, host: @host, env: @env, auth_path: @auth_path)
    expanded = values.is_a?(String) ? values : Riffer::Rig::Mcp::Auth.expand(declaration.templates, values)
    return declaration.with_templates(expanded) unless expanded.is_a?(String)

    @host.notify("MCP server #{name} failed to register: #{expanded}", level: :error)
    nil
  end

  # @rbs name: String
  # @rbs declaration: Riffer::Rig::Mcp::Declaration
  # @rbs return: Riffer::Rig::Mcp::Server?
  def register_server(name, declaration)
    command = declaration.command
    return start(name, command, declaration) if command

    url = declaration.url #: String
    unless https?(url)
      @host.notify("MCP server #{name} failed to register: its url is not a valid https:// URL", level: :error)
      return nil
    end

    Riffer::Rig::Mcp::Server.new(
      declaration: declaration,
      tools: @client.tools(name:, url:, headers: declaration.headers),
      process: nil
    )
  rescue StandardError => e
    @host.notify("MCP server #{name} failed to register: #{e.message}", level: :error)
    nil
  end

  # @rbs name: String
  # @rbs command: String
  # @rbs declaration: Riffer::Rig::Mcp::Declaration
  # @rbs return: Riffer::Rig::Mcp::Server
  def start(name, command, declaration)
    process = @stdio.new(command:, args: declaration.args, env: declaration.env, cwd: @cwd)
    Riffer::Rig::Mcp::Server.new(declaration:, tools: process.tools(name), process:)
  end

  # @rbs url: String
  # @rbs return: bool
  def https?(url)
    uri = URI.parse(url)
    uri.is_a?(URI::HTTPS) && !uri.host.nil?
  rescue URI::InvalidURIError
    false
  end
end
