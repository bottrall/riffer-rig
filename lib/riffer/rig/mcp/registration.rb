# frozen_string_literal: true

require 'mcp'
require 'uri'

class Riffer::Rig::Mcp::Registration
  # @dynamic tools
  attr_reader :tools #: Array[singleton(Riffer::Tool)]

  # Lists the server's tools before returning, so a server that can't be reached raises and is never registered.
  # @rbs name: String
  # @rbs endpoint: String
  # @rbs headers: Hash[String, String]
  # @rbs return: void
  def initialize(name:, endpoint:, headers:)
    raise ArgumentError, 'MCP manifest name is required' if name.empty?
    raise ArgumentError, 'MCP manifest endpoint must be a valid HTTPS URL' unless https?(endpoint)

    client = MCP::Client.new(transport: MCP::Client::HTTP.new(url: endpoint, headers: headers))
    @tools = Riffer::Rig::Mcp::Tools.build(name, client, client.tools).freeze
    @retired = false
  end

  # @rbs return: void
  def retire!
    @retired = true
  end

  # @rbs return: bool
  def retired?
    @retired
  end

  private

  # @rbs endpoint: String
  # @rbs return: bool
  def https?(endpoint)
    uri = URI.parse(endpoint)
    uri.is_a?(URI::HTTPS) && !uri.host.nil?
  rescue URI::InvalidURIError
    false
  end
end
