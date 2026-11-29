# frozen_string_literal: true

require 'uri'

class Riffer::Rig::Runtime::McpRegistrar
  # @rbs @client: Riffer::Rig::Mcp::_Client
  # @rbs @host: Riffer::Rig::Hosts::_Host
  # @rbs @env: Riffer::Rig::Env
  # @rbs @auth_path: String
  # @rbs @servers: Hash[String, Riffer::Rig::Mcp::Server]

  # @rbs client: Riffer::Rig::Mcp::_Client
  # @rbs host: Riffer::Rig::Hosts::_Host
  # @rbs env: Riffer::Rig::Env
  # @rbs auth_path: String
  # @rbs return: void
  def initialize(client:, host:, env:, auth_path:)
    @client = client
    @host = host
    @env = env
    @auth_path = auth_path
    @servers = {}
  end

  # @rbs declarations: Hash[String, Riffer::Rig::Mcp::Declaration]
  # @rbs return: Hash[String, Riffer::Rig::Mcp::Server]
  def register(declarations)
    @servers = declarations.filter_map do |name, declaration|
      resolved = resolve(name, declaration)
      next nil unless resolved

      live = @servers[name]
      server = live && live.declaration == resolved ? live : register_server(name, resolved)
      [name, server] if server
    end.to_h
  end

  private

  # The stored declaration is the resolved one, so a later register compares
  # resolved headers and re-registers when the credentials changed.
  # @rbs name: String
  # @rbs declaration: Riffer::Rig::Mcp::Declaration
  # @rbs return: Riffer::Rig::Mcp::Declaration?
  def resolve(name, declaration)
    return declaration if declaration.auth.empty?

    values = Riffer::Rig::Mcp::Auth.resolve(name, declaration.auth, host: @host, env: @env, auth_path: @auth_path)
    headers = values.is_a?(String) ? values : Riffer::Rig::Mcp::Auth.expand(declaration.headers, values)
    return declaration.with_headers(headers) unless headers.is_a?(String)

    @host.notify("MCP server #{name} failed to register: #{headers}", level: :error)
    nil
  end

  # @rbs name: String
  # @rbs declaration: Riffer::Rig::Mcp::Declaration
  # @rbs return: Riffer::Rig::Mcp::Server?
  def register_server(name, declaration)
    url = declaration.url
    unless url
      @host.notify("MCP server #{name} runs over stdio, which riffer-rig cannot connect to", level: :error)
      return nil
    end
    unless https?(url)
      @host.notify("MCP server #{name} failed to register: its url is not a valid https:// URL", level: :error)
      return nil
    end

    Riffer::Rig::Mcp::Server.new(
      declaration: declaration,
      tools: @client.tools(name:, url:, headers: declaration.headers)
    )
  rescue StandardError => e
    @host.notify("MCP server #{name} failed to register: #{e.message}", level: :error)
    nil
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
