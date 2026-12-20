# frozen_string_literal: true

require 'test_helper'

describe 'Riffer::Rig::Bundled::Mcp' do
  def registered(settings)
    registrar = Riffer::Rig::Registrar.new('mcp', settings)
    Riffer::Rig::Bundled::Mcp.run(registrar)
    registrar
  end

  let(:up_front) { { servers: { web: { url: 'https://web.example/mcp', defer: false } } } }
  let(:mixed) do
    { servers: { web: { url: 'https://web.example/mcp', defer: false }, docs: { url: 'https://docs.example/mcp' } } }
  end

  it 'is named mcp' do
    assert_equal 'mcp', Riffer::Rig::Bundled::Mcp.name
  end

  it 'fails to load a server without a url' do
    assert_raises(KeyError) { registered({ servers: { docs: { headers: {} } } }) }
  end

  it 'declares nothing without servers' do
    assert_empty registered({}).mcp_servers
  end

  it 'registers no search tool without servers' do
    assert_empty registered({}).tools
  end

  it 'adds no prompt section without servers' do
    assert_empty registered({}).prompts
  end

  it 'registers no search tool when every server gives its tools up front' do
    assert_empty registered(up_front).tools
  end

  it 'adds no prompt section when every server gives its tools up front' do
    assert_empty registered(up_front).prompts
  end

  it 'declares every server under servers' do
    settings = { servers: { docs: { url: 'https://docs.example/mcp' }, web: { url: 'https://web.example/mcp' } } }

    assert_equal %w[docs web], registered(settings).mcp_servers.keys
  end

  it 'passes the url and headers with string header names' do
    settings = { servers: { web: { url: 'https://web.example/mcp', headers: { 'X-Token': 't' } } } }

    assert_equal(
      Riffer::Rig::Mcp::Declaration.new(url: 'https://web.example/mcp', headers: { 'X-Token' => 't' }, defer: true),
      registered(settings).mcp_servers.fetch('web')
    )
  end

  it 'gives a server without headers none' do
    assert_empty registered({ servers: { web: { url: 'https://web.example/mcp' } } }).mcp_servers.fetch('web').headers
  end

  it 'passes the auth block through' do
    settings = { servers: { web: { url: 'https://web.example/mcp', auth: { api_key: ['WEB_API_KEY'] } } } }

    assert_equal(
      Riffer::Rig::Mcp::Declaration.new(
        url: 'https://web.example/mcp',
        headers: {},
        auth: { api_key: ['WEB_API_KEY'] },
        defer: true
      ),
      registered(settings).mcp_servers.fetch('web')
    )
  end

  it 'gives a server without auth none' do
    assert_empty registered({ servers: { web: { url: 'https://web.example/mcp' } } }).mcp_servers.fetch('web').auth
  end

  it 'defers the tools of a server by default' do
    assert registered({ servers: { web: { url: 'https://web.example/mcp' } } }).mcp_servers.fetch('web').defer
  end

  it 'gives the tools of a server with defer false up front' do
    refute registered(up_front).mcp_servers.fetch('web').defer
  end

  it 'registers the search tool when a server defers its tools' do
    assert_equal({ 'mcp_search' => Riffer::Rig::Tools::McpSearch }, registered(mixed).tools)
  end

  it 'names the servers that defer their tools in a prompt section' do
    assert_equal(
      'The tools of these MCP servers are not in your tool list: docs. ' \
      'Load the ones a task needs with mcp_search before calling them.',
      registered(mixed).prompts.fetch(:mcp).call(nil)
    )
  end
end
