# frozen_string_literal: true

require 'test_helper'

describe 'Riffer::Rig::Bundled::Mcp' do
  def registered(settings)
    registrar = Riffer::Rig::Registrar.new('mcp', settings)
    Riffer::Rig::Bundled::Mcp.run(registrar)
    registrar
  end

  it 'is named mcp' do
    assert_equal 'mcp', Riffer::Rig::Bundled::Mcp.name
  end

  it 'declares nothing without servers' do
    assert_empty registered({}).mcp_servers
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
    settings = { servers: { web: { url: 'https://web.example/mcp', defer: false } } }

    refute registered(settings).mcp_servers.fetch('web').defer
  end

  it 'passes the command, args and env with string variable names' do
    settings = { servers: { local: { command: 'npx', args: ['server'], env: { TOKEN: 't' } } } }

    assert_equal(
      Riffer::Rig::Mcp::Declaration.new(command: 'npx', args: ['server'], env: { 'TOKEN' => 't' }, defer: true),
      registered(settings).mcp_servers.fetch('local')
    )
  end

  it 'names only the servers that defer in its prompt section' do
    web = { url: 'https://web.example/mcp', defer: false }
    prompts = registered({ servers: { web: web, docs: { url: 'https://docs.example/mcp' } } }).prompts

    assert_includes prompts.fetch(:mcp).call(nil), 'not in your tool list: docs.'
  end
end
