# frozen_string_literal: true

require 'test_helper'
require 'mcp'

class CallingClient
  attr_reader :calls #: Array[[String?, Hash[Symbol, untyped]?]]

  # @rbs result: Hash[String, untyped]
  # @rbs return: void
  def initialize(result = { 'content' => [] })
    @result = result
    @calls = []
  end

  # @rbs name: String?
  # @rbs arguments: Hash[Symbol, untyped]?
  # @rbs return: Hash[String, untyped]
  def call_tool(name: nil, arguments: nil)
    @calls << [name, arguments]
    { 'result' => @result }
  end
end

describe Riffer::Rig::Mcp::Tools do
  def definition(name: 'search', description: 'Searches the docs.', input_schema: { 'type' => 'object' })
    MCP::Client::Tool.new(name: name, description: description, input_schema: input_schema)
  end

  def tool(client = CallingClient.new, server: 'docs', **)
    Riffer::Rig::Mcp::Tools.build(server, client, [definition(**)]).first
  end

  def called(result)
    tool(CallingClient.new(result)).new.call(context: nil).to_h
  end

  it 'builds a tool class per definition' do
    tools = Riffer::Rig::Mcp::Tools.build('docs', CallingClient.new, [definition, definition(name: 'fetch')])

    assert_equal %w[docs__search docs__fetch], tools.map(&:name)
  end

  it 'replaces each character outside the identifier set with _' do
    assert_equal 'my_docs__find_files-now', tool(server: 'my.docs', name: 'find files-now').name
  end

  it 'describes a tool by its description' do
    assert_equal 'Searches the docs.', tool.description
  end

  it 'describes a tool without a description by its name' do
    assert_equal 'search', tool(description: nil).description
  end

  it 'describes a tool with an empty description by its name' do
    assert_equal 'search', tool(description: '').description
  end

  it 'passes the server schema through as its parameters' do
    schema = { 'type' => 'object', 'properties' => { 'query' => { 'type' => 'string' } } }

    assert_equal schema, tool(input_schema: schema).parameters_schema(strict: true)
  end

  it 'calls the server tool by its own name with the arguments' do
    client = CallingClient.new
    tool(client, name: 'find files').new.call(context: nil, query: 'rig')

    assert_equal [['find files', { query: 'rig' }]], client.calls
  end

  it 'returns the text of the result content' do
    content = [{ 'type' => 'text', 'text' => 'a' }, { 'type' => 'image', 'data' => 'x' },
               { 'type' => 'text', 'text' => 'b' }]

    assert_equal Riffer::Tools::Response.text('ab').to_h, called({ 'content' => content })
  end

  it 'returns a result without content as empty text' do
    assert_equal Riffer::Tools::Response.text('').to_h, called({})
  end

  it 'returns an isError result as a tool error' do
    result = { 'content' => [{ 'type' => 'text', 'text' => 'no such doc' }], 'isError' => true }

    assert_equal Riffer::Tools::Response.error('no such doc').to_h, called(result)
  end
end
