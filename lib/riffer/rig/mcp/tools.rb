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
    tool_name = "#{sanitize(server)}__#{sanitize(definition.name)}"
    summary = definition.description.to_s.empty? ? definition.name : definition.description
    schema = definition.input_schema
    server_tool = definition.name

    # steep does not model Class.new's class_eval semantics, so the block body
    # typechecks against the enclosing module.
    # steep:ignore:start
    Class.new(Riffer::Tool) do
      identifier tool_name
      description summary
      define_singleton_method(:parameters_schema) { |strict: false| schema } # rubocop:disable Lint/UnusedBlockArgument -- riffer calls parameters_schema(strict:), so the keyword keeps its name

      define_method(:call) do |context:, **arguments| # rubocop:disable Lint/UnusedBlockArgument -- riffer passes context: to every call
        result = client.call_tool(name: server_tool, arguments: arguments).fetch('result')
        content = (result['content'] || []).filter_map { |item| item['text'] }.join

        result['isError'] ? error(content) : text(content)
      end
    end
    # steep:ignore:end
  end
end
