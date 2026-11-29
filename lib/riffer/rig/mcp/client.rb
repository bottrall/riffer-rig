# frozen_string_literal: true

require 'mcp'

module Riffer::Rig::Mcp::Client
  extend self

  # @rbs name: String
  # @rbs url: String
  # @rbs headers: Hash[String, String]
  # @rbs return: Array[singleton(Riffer::Tool)]
  def tools(name:, url:, headers:)
    client = MCP::Client.new(transport: MCP::Client::HTTP.new(url: url, headers: headers))
    Riffer::Rig::Mcp::Tools.build(name, client, client.tools)
  end
end
