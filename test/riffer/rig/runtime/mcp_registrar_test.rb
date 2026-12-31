# frozen_string_literal: true

require 'test_helper'
require_relative '../../../support/confirming_host'
require_relative '../../../support/listing_mcp_client'

class RecordingProcess
  # @rbs command: String
  # @rbs closed: Array[String]
  # @rbs error: Exception?
  # @rbs return: void
  def initialize(command, closed, error)
    @command = command
    @closed = closed
    @error = error
  end

  # @rbs name: String
  # @rbs return: Array[singleton(Riffer::Tool)]
  def tools(name)
    raise @error if @error

    ListingMcpClient.new.tools(name: name, url: '', headers: {})
  end

  # @rbs return: void
  def close
    @closed << @command
  end
end

class RecordingStdio
  attr_reader :started #: Array[Hash[Symbol, untyped]]
  attr_reader :closed #: Array[String]

  # @rbs errors: Hash[String, Exception]
  # @rbs return: void
  def initialize(errors = {})
    @errors = errors
    @started = []
    @closed = []
  end

  # @rbs **options: untyped
  # @rbs return: RecordingProcess
  def new(**options)
    @started << options
    command = options.fetch(:command)
    RecordingProcess.new(command, @closed, @errors[command])
  end
end

describe Riffer::Rig::Runtime::McpRegistrar do
  before do
    @stdio = RecordingStdio.new
    @client = ListingMcpClient.new
    @auth_dir = Dir.mktmpdir('rig-mcp-auth')
    @auth_path = File.join(@auth_dir, '.riffer', 'auth.json')
    @host = Riffer::Rig::Hosts::Mirror.new(Riffer::Rig::Hosts::Null.new)
  end

  after do
    FileUtils.remove_entry(@auth_dir)
  end

  def registrar(client: @client, stdio: @stdio, host: @host, env: {})
    Riffer::Rig::Runtime::McpRegistrar.new(
      client: client, cwd: '/project', host: host, env: Riffer::Rig::Env.new(env), auth_path: @auth_path, stdio: stdio
    )
  end

  def running(command = 'server', **)
    Riffer::Rig::Mcp::Declaration.new(command: command, **)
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

  def registered(built, declarations)
    servers = nil
    built.register(declarations) { |registering| servers = registering }
    servers
  end

  def raised
    yield
    nil
  rescue RuntimeError, Interrupt => e
    e.class
  end

  def error(message)
    Riffer::Rig::Events::Notify.new(message, :error)
  end

  describe '#register' do
    it 'reports a server whose credential cannot be resolved through notify' do
      registered(registrar, { 'web' => authed })
      notice = 'MCP server web failed to register: MCP server web has no api_key (KAGI_API_KEY); ' \
               'set it in the environment or run riffer interactively to paste it'

      assert_equal [error(notice)], @host.drain
    end

    it 'leaves out a server whose credential cannot be resolved' do
      assert_empty registered(registrar, { 'web' => authed })
    end

    it 'reports a header naming an undeclared field through notify' do
      declaration = serving(headers: { 'X-Token' => '${token}' }, auth: { api_key: ['KAGI_API_KEY'] })
      registered(registrar(env: { 'KAGI_API_KEY' => 'kagi-key' }), { 'web' => declaration })
      notice = 'MCP server web failed to register: the auth block does not declare ${token}'

      assert_equal [error(notice)], @host.drain
    end

    it 'lists a server with its auth-resolved headers' do
      registered(registrar(env: { 'KAGI_API_KEY' => 'kagi-key' }), { 'web' => authed })

      assert_equal [['web', web_url, { 'X-Token' => 'Bearer kagi-key' }]], @client.listed
    end

    it 'prompts once for a missing credential and lists with the answer' do
      registered(registrar(host: ConfirmingHost.new(['pasted'])), { 'web' => authed })

      assert_equal [['web', web_url, { 'X-Token' => 'Bearer pasted' }]], @client.listed
    end

    it 'keeps the server of a registered server declared the same' do
      built = registrar
      before = registered(built, { 'web' => serving }).fetch('web')

      assert_same before, registered(built, { 'web' => serving }).fetch('web')
    end

    it 'keeps the server of a registered server whose auth block resolves the same' do
      built = registrar(env: { 'KAGI_API_KEY' => 'kagi-key' })
      before = registered(built, { 'web' => authed }).fetch('web')

      assert_same before, registered(built, { 'web' => authed }).fetch('web')
    end

    it 'lists again a server whose url changed' do
      built = registrar
      before = registered(built, { 'web' => serving }).fetch('web')

      refute_same before, registered(built, { 'web' => serving(url: 'https://alt.test/mcp') }).fetch('web')
    end

    it 'lists again a server whose headers changed' do
      built = registrar
      before = registered(built, { 'web' => serving }).fetch('web')

      refute_same before, registered(built, { 'web' => serving(headers: { 'X-Token' => 'new' }) }).fetch('web')
    end

    it 'starts a stdio server in the working directory' do
      registered(registrar, { 'local' => running(args: ['--x'], env: { 'A' => 'a' }) })

      assert_equal [{ command: 'server', args: ['--x'], env: { 'A' => 'a' }, cwd: '/project' }], @stdio.started
    end

    it 'starts a stdio server with its auth-resolved env' do
      declaration = running(env: { 'TOKEN' => '${api_key}' }, auth: { api_key: ['LOCAL_KEY'] })
      registered(registrar(env: { 'LOCAL_KEY' => 'k' }), { 'local' => declaration })

      assert_equal({ 'TOKEN' => 'k' }, @stdio.started.first.fetch(:env))
    end

    it 'gives a stdio server the tools it lists' do
      servers = registered(registrar, { 'local' => running })

      assert_equal %w[local__ping], servers.fetch('local').tools.map(&:name)
    end

    it 'reports a stdio server that cannot start through notify' do
      stdio = RecordingStdio.new({ 'server' => RuntimeError.new('no such command') })
      registered(registrar(stdio: stdio), { 'local' => running })

      assert_equal [error('MCP server local failed to register: no such command')], @host.drain
    end

    it 'reports a server with a non-HTTPS url through notify' do
      registered(registrar, { 'plain' => serving(url: 'http://127.0.0.1/mcp') })

      assert_equal [error('MCP server plain failed to register: its url is not a valid https:// URL')], @host.drain
    end

    it 'reports a server with an unparseable url through notify' do
      registered(registrar, { 'bad' => serving(url: 'https://exa mple.test/mcp') })

      assert_equal [error('MCP server bad failed to register: its url is not a valid https:// URL')], @host.drain
    end

    it 'reports a server with a hostless url through notify' do
      registered(registrar, { 'bare' => serving(url: 'https:/mcp') })

      assert_equal [error('MCP server bare failed to register: its url is not a valid https:// URL')], @host.drain
    end

    it 'leaves a server with a non-HTTPS url unlisted' do
      registered(registrar, { 'plain' => serving(url: 'http://127.0.0.1/mcp') })

      assert_empty @client.listed
    end

    it 'lists a server with its name, url and declared headers' do
      registered(registrar, { 'web' => serving(headers: { 'X-Token' => 'secret' }) })

      assert_equal [['web', web_url, { 'X-Token' => 'secret' }]], @client.listed
    end

    it 'gives each server the tools its client lists' do
      servers = registered(registrar, { 'web' => serving })

      assert_equal %w[web__ping], servers.fetch('web').tools.map(&:name)
    end

    it 'reports a server whose tools cannot be listed through notify' do
      registered(registrar(client: ListingMcpClient.new(RuntimeError.new('unreachable'))), { 'gone' => serving })

      assert_equal [error('MCP server gone failed to register: unreachable')], @host.drain
    end

    it 'returns a server per declaration under its name' do
      servers = registered(registrar, { 'web' => serving, 'alt' => serving(url: 'https://alt.test/mcp') })

      assert_equal %w[web alt], servers.keys
    end

    it 'registers the servers around one that fails' do
      servers = registered(registrar, { 'plain' => serving(url: 'http://127.0.0.1/mcp'), 'web' => serving })

      assert_equal %w[web], servers.keys
    end

    it 'lists again a server a later register left out' do
      built = registrar
      registered(built, { 'web' => serving, 'alt' => serving(url: 'https://alt.test/mcp') })
      registered(built, { 'alt' => serving(url: 'https://alt.test/mcp') })
      registered(built, { 'web' => serving })

      assert_equal %w[web alt web], @client.listed.map(&:first)
    end

    it 'stops the stdio servers it started when it is interrupted' do
      stdio = RecordingStdio.new({ 'slow' => Interrupt.new })
      declarations = { 'a' => running('a'), 'b' => running('slow') }
      error = raised { registered(registrar(stdio: stdio), declarations) }

      assert_equal [Interrupt, %w[a]], [error, stdio.closed]
    end

    it 'leaves a stdio server declared the same running' do
      built = registrar
      2.times { registered(built, { 'local' => running }) }

      assert_empty @stdio.closed
    end

    it 'leaves a stdio server it replaced running' do
      built = registrar
      registered(built, { 'local' => running('old') })
      registered(built, { 'local' => running('new') })

      assert_empty @stdio.closed
    end

    it 'stops only the stdio server it started when its block raises' do
      built = registrar
      registered(built, { 'local' => running('old') })
      error = raised { built.register({ 'local' => running('new') }) { raise 'boom' } }

      assert_equal [RuntimeError, %w[new]], [error, @stdio.closed]
    end
  end

  describe '#stop_replaced' do
    it 'stops a stdio server whose declaration changed' do
      built = registrar
      registered(built, { 'local' => running('old') })
      registered(built, { 'local' => running('new') })
      built.stop_replaced

      assert_equal %w[old], @stdio.closed
    end

    it 'stops a stdio server that is no longer declared' do
      built = registrar
      registered(built, { 'local' => running })
      registered(built, {})
      built.stop_replaced

      assert_equal %w[server], @stdio.closed
    end

    it 'stops the servers replaced by every register since the last stop' do
      built = registrar
      %w[a b c].each { |command| registered(built, { 'local' => running(command) }) }
      built.stop_replaced

      assert_equal %w[a b], @stdio.closed
    end

    it 'stops a replaced server once' do
      built = registrar
      registered(built, { 'local' => running })
      registered(built, {})
      2.times { built.stop_replaced }

      assert_equal %w[server], @stdio.closed
    end
  end

  describe '#close' do
    it 'stops the stdio servers it replaced' do
      built = registrar
      registered(built, { 'local' => running })
      registered(built, {})
      built.close

      assert_equal %w[server], @stdio.closed
    end

    it 'stops the stdio servers' do
      built = registrar
      registered(built, { 'web' => serving, 'a' => running('a'), 'b' => running('b') })
      built.close

      assert_equal %w[a b], @stdio.closed
    end
  end
end
