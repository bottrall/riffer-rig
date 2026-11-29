# frozen_string_literal: true

require 'test_helper'
require_relative '../../../support/confirming_host'
require_relative '../../../support/listing_mcp_client'

describe Riffer::Rig::Runtime::McpRegistrar do
  before do
    @client = ListingMcpClient.new
    @auth_dir = Dir.mktmpdir('rig-mcp-auth')
    @auth_path = File.join(@auth_dir, '.riffer', 'auth.json')
    @host = Riffer::Rig::Hosts::Mirror.new(Riffer::Rig::Hosts::Null.new)
  end

  after do
    FileUtils.remove_entry(@auth_dir)
  end

  def registrar(client: @client, host: @host, env: {})
    Riffer::Rig::Runtime::McpRegistrar.new(
      client: client, host: host, env: Riffer::Rig::Env.new(env), auth_path: @auth_path
    )
  end

  def web_url
    'https://web.test/mcp'
  end

  def serving(url: web_url, headers: {}, auth: {})
    Riffer::Rig::Mcp::Declaration.new(url: url, headers: headers, auth: auth)
  end

  def authed
    serving(headers: { 'X-Token' => 'Bearer ${api_key}' }, auth: { api_key: ['KAGI_API_KEY'] })
  end

  def error(message)
    Riffer::Rig::Events::Notify.new(message, :error)
  end

  describe '#register' do
    it 'reports a server whose credential cannot be resolved through notify' do
      registrar.register({ 'web' => authed })
      notice = 'MCP server web failed to register: MCP server web has no api_key (KAGI_API_KEY); ' \
               'set it in the environment or run riffer interactively to paste it'

      assert_equal [error(notice)], @host.drain
    end

    it 'leaves out a server whose credential cannot be resolved' do
      assert_empty registrar.register({ 'web' => authed })
    end

    it 'reports a header naming an undeclared field through notify' do
      declaration = serving(headers: { 'X-Token' => '${token}' }, auth: { api_key: ['KAGI_API_KEY'] })
      registrar(env: { 'KAGI_API_KEY' => 'kagi-key' }).register({ 'web' => declaration })
      notice = 'MCP server web failed to register: header references ${token}, which the auth block does not declare'

      assert_equal [error(notice)], @host.drain
    end

    it 'lists a server with its auth-resolved headers' do
      registrar(env: { 'KAGI_API_KEY' => 'kagi-key' }).register({ 'web' => authed })

      assert_equal [['web', web_url, { 'X-Token' => 'Bearer kagi-key' }]], @client.listed
    end

    it 'prompts once for a missing credential and lists with the answer' do
      registrar(host: ConfirmingHost.new(['pasted'])).register({ 'web' => authed })

      assert_equal [['web', web_url, { 'X-Token' => 'Bearer pasted' }]], @client.listed
    end

    it 'keeps the server of a registered server declared the same' do
      built = registrar
      before = built.register({ 'web' => serving }).fetch('web')

      assert_same before, built.register({ 'web' => serving }).fetch('web')
    end

    it 'keeps the server of a registered server whose auth block resolves the same' do
      built = registrar(env: { 'KAGI_API_KEY' => 'kagi-key' })
      before = built.register({ 'web' => authed }).fetch('web')

      assert_same before, built.register({ 'web' => authed }).fetch('web')
    end

    it 'lists again a server whose url changed' do
      built = registrar
      before = built.register({ 'web' => serving }).fetch('web')

      refute_same before, built.register({ 'web' => serving(url: 'https://alt.test/mcp') }).fetch('web')
    end

    it 'lists again a server whose headers changed' do
      built = registrar
      before = built.register({ 'web' => serving }).fetch('web')

      refute_same before, built.register({ 'web' => serving(headers: { 'X-Token' => 'new' }) }).fetch('web')
    end

    it 'reports a stdio server through notify at error level' do
      registrar.register({ 'local' => Riffer::Rig::Mcp::Declaration.new(command: 'echo') })

      assert_equal [error('MCP server local runs over stdio, which riffer-rig cannot connect to')], @host.drain
    end

    it 'reports a stdio server with auth as unsupported rather than raising' do
      stdio = Riffer::Rig::Mcp::Declaration.new(command: 'echo', auth: { api_key: ['LOCAL_KEY'] })
      registrar(env: { 'LOCAL_KEY' => 'k' }).register({ 'local' => stdio })

      assert_equal [error('MCP server local runs over stdio, which riffer-rig cannot connect to')], @host.drain
    end

    it 'leaves out a stdio server' do
      assert_empty registrar.register({ 'local' => Riffer::Rig::Mcp::Declaration.new(command: 'echo') })
    end

    it 'reports a server with a non-HTTPS url through notify' do
      registrar.register({ 'plain' => serving(url: 'http://127.0.0.1/mcp') })

      assert_equal [error('MCP server plain failed to register: its url is not a valid https:// URL')], @host.drain
    end

    it 'reports a server with an unparseable url through notify' do
      registrar.register({ 'bad' => serving(url: 'https://exa mple.test/mcp') })

      assert_equal [error('MCP server bad failed to register: its url is not a valid https:// URL')], @host.drain
    end

    it 'reports a server with a hostless url through notify' do
      registrar.register({ 'bare' => serving(url: 'https:/mcp') })

      assert_equal [error('MCP server bare failed to register: its url is not a valid https:// URL')], @host.drain
    end

    it 'leaves a server with a non-HTTPS url unlisted' do
      registrar.register({ 'plain' => serving(url: 'http://127.0.0.1/mcp') })

      assert_empty @client.listed
    end

    it 'lists a server with its name, url and declared headers' do
      registrar.register({ 'web' => serving(headers: { 'X-Token' => 'secret' }) })

      assert_equal [['web', web_url, { 'X-Token' => 'secret' }]], @client.listed
    end

    it 'gives each server the tools its client lists' do
      servers = registrar.register({ 'web' => serving })

      assert_equal %w[web__ping], servers.fetch('web').tools.map(&:name)
    end

    it 'reports a server whose tools cannot be listed through notify' do
      registrar(client: ListingMcpClient.new(RuntimeError.new('unreachable'))).register({ 'gone' => serving })

      assert_equal [error('MCP server gone failed to register: unreachable')], @host.drain
    end

    it 'returns a server per declaration under its name' do
      servers = registrar.register({ 'web' => serving, 'alt' => serving(url: 'https://alt.test/mcp') })

      assert_equal %w[web alt], servers.keys
    end

    it 'registers the servers around one that fails' do
      servers = registrar.register({ 'plain' => serving(url: 'http://127.0.0.1/mcp'), 'web' => serving })

      assert_equal %w[web], servers.keys
    end

    it 'lists again a server a later register left out' do
      built = registrar
      built.register({ 'web' => serving, 'alt' => serving(url: 'https://alt.test/mcp') })
      built.register({ 'alt' => serving(url: 'https://alt.test/mcp') })
      built.register({ 'web' => serving })

      assert_equal %w[web alt web], @client.listed.map(&:first)
    end
  end
end
