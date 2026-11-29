# frozen_string_literal: true

module Riffer::Rig::Mcp::Tools
  extend self

  # @rbs server: String
  # @rbs client: MCP::Client
  # @rbs definitions: Array[MCP::Client::Tool]
  # @rbs return: Array[singleton(Riffer::Tool)]
  def build(server, client, definitions)
    definitions.map { |definition| tool_class(server, client, definition) }
  end

  private

  # @rbs component: String
  # @rbs return: String
  def sanitize(component)
    component.gsub(/[^a-zA-Z0-9_-]/, '_')
  end

  # @rbs server: String
  # @rbs client: MCP::Client
  # @rbs definition: MCP::Client::Tool
  # @rbs return: singleton(Riffer::Tool)
  def tool_class(server, client, definition)
    tool = Class.new(Riffer::Tool) #: singleton(Riffer::Tool)
    tool.identifier("#{sanitize(server)}__#{sanitize(definition.name)}")
    tool.description(definition.description.to_s.empty? ? definition.name : definition.description)
    tool.define_singleton_method(:parameters_schema) { |strict: false| definition.input_schema } # rubocop:disable Lint/UnusedBlockArgument -- riffer calls parameters_schema(strict:), so the keyword keeps its name
    tool.define_method(:call) do |context:, **arguments| # rubocop:disable Lint/UnusedBlockArgument -- riffer passes context: to every call
      # @type var arguments: Hash[Symbol, untyped]
      result = client.call_tool(name: definition.name, arguments: arguments).fetch('result')
      content = result['content'].to_a.filter_map { |item| item['text'] }.join
      result['isError'] ? Riffer::Tools::Response.error(content) : Riffer::Tools::Response.text(content)
    end
    tool
  end
end
