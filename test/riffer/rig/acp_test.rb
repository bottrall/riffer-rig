# frozen_string_literal: true

require 'test_helper'
require 'acp/sdk'
require_relative '../../support/confirming_host'
require_relative '../../support/host_namespace'
require_relative '../../support/rig_files'

class SignallingJobWait
  attr_reader :waits
  attr_writer :after_wait

  def initialize
    @job_wait = Riffer::Rig::ACP::JobWait.new
    @waits = Queue.new
    @after_wait = -> {}
  end

  def call(runtime, &)
    @waits << true
    @job_wait.call(runtime, &).tap { @after_wait.call }
  end
end

describe Riffer::Rig::ACP do
  include HostNamespace
  include RigFiles

  before do
    @home = Dir.mktmpdir
    @cwd = Dir.mktmpdir
    @updates = [] #: Array[ACP::Types::SessionNotification]
    @permissions = [] #: Array[ACP::Types::RequestPermissionRequest]
    @built_runtimes = [] #: Array[Riffer::Rig::Runtime]
    @servers = nil #: Hash[String, Riffer::Rig::Mcp::Declaration]?

    @served = [] #: Array[[IO, Thread, IO]]
    @env = Riffer::Rig::Env.new('MOCK_API_KEY' => 'mock-key', 'RIFFER_MODEL' => 'mock/test')
    @job_wait = SignallingJobWait.new
    @build = lambda do |cwd, host, servers|
      @servers = servers
      runtime = Riffer::Rig::ACP.build_runtime(cwd, host, servers, env: @env, home: @home)
      @built_runtimes << runtime
      runtime
    end
    @agent, @connection = serve(@env, build: @build)
  end

  after do
    hang_up
    FileUtils.remove_entry(@home)
    FileUtils.remove_entry(@cwd)
  end

  def hang_up
    @served.each do |input, thread, output|
      input.close unless input.closed?
      thread.join(5)
      output.close unless output.closed?
    end
  end

  def reconnect(adopt:)
    hang_up
    @agent, @connection = serve(@env, build: @build, adopt: adopt)
  end

  def serve(env, build: nil, adopt: nil, job_wait: @job_wait)
    agent_input_r, agent_input_w = IO.pipe
    agent_output_r, agent_output_w = IO.pipe
    agent = Riffer::Rig::ACP.new(
      input: agent_input_r,
      output: agent_output_w,
      env: env,
      home: @home,
      cwd: @cwd,
      build: build,
      adopt: adopt,
      job_wait: job_wait
    )
    @served << [agent_input_w, Thread.new { agent.run }, agent_output_w]
    connection = ACP::ClientConnection.build(
      transport: ACP::Transport::Stdio.new(input: agent_output_r, output: agent_input_w),
      permission: lambda { |request|
        @permissions << request
        allow
      },
      updates: ->(notification) { @updates << notification }
    )
    connection.start
    connection.connect(ACP::Types::InitializeRequest.new(protocol_version: 1))
    [agent, connection]
  end

  def invalid_env_connection
    serve(Riffer::Rig::Env::Invalid.new('RIFFER_MODEL: rejected')).last
  end

  def allow
    ACP::Types::RequestPermissionResponse.new(
      outcome: ACP::Types::RequestPermissionOutcome::Selected.new(option_id: 'allow')
    )
  end

  def new_session(mcp_servers: [])
    @connection.new_session(ACP::Types::NewSessionRequest.new(cwd: @cwd, mcp_servers: mcp_servers))
  end

  def ready_session
    session = new_session
    wait_for do
      @updates.any? { |notification| notification.update.is_a?(ACP::Types::SessionUpdate::AvailableCommandsUpdate) }
    end
    session
  end

  def start_job(runtime, command)
    jobs = runtime.agent.context[:jobs] #: Riffer::Rig::Runtime::Jobs
    jobs.register(Process.spawn(command, pgroup: true), command, File.open(File::NULL))
  end

  def ended_job(runtime)
    exits = Queue.new
    runtime.on_job_exit { |completion| exits << completion }
    start_job(runtime, 'true')
    exits.pop(timeout: 5)
  end

  def record_session_end(marker)
    FileUtils.mkdir_p(File.join(@home, '.riffer'))
    File.write(File.join(@home, '.riffer', 'rig.rb'), <<~RUBY)
      Riffer::Rig.extension('acp_close_probe') do |rig|
        rig.on(:session_end) { |event| File.write(#{marker.inspect}, event.reason.to_s) }
      end
    RUBY
  end

  def write_home_command(name)
    write_rig(:home, <<~RUBY)
      Riffer::Rig.extension('acp_command_probe') do |rig|
        rig.command(#{name.inspect}, description: 'Probes') { |_ctx| nil }
      end
    RUBY
  end

  def sent_commands(updates)
    updates.grep(ACP::Types::SessionUpdate::AvailableCommandsUpdate).flat_map do |update|
      update.available_commands.map(&:name)
    end
  end

  def prompt_request(session_id, text)
    ACP::Types::PromptRequest.new(session_id: session_id, prompt: [ACP::Types::ContentBlock::Text.new(text: text)])
  end

  def prompt(session_id, text)
    updates = [] #: Array[ACP::Types::SessionUpdate::t]
    response = @connection.prompt_session(prompt_request(session_id, text)) { |update| updates << update }
    [response, updates]
  end

  def save_session(text)
    session = new_session
    reply('Reply.')
    prompt(session.session_id, text)
    session
  end

  def load(session_id, mcp_servers: [])
    updates = [] #: Array[ACP::Types::SessionUpdate::t]
    response = @connection.load_session(
      ACP::Types::LoadSessionRequest.new(cwd: @cwd, mcp_servers: mcp_servers, session_id: session_id)
    ) { |update| updates << update }
    [response, updates]
  end

  def adopt_session
    session = save_session('hello')
    reconnect(adopt: ->(id) { @built_runtimes.find { |runtime| runtime.id == id } })
    session
  end

  def prompts_seen_by(runtime)
    runtime.to_h[:messages].filter_map { |message| message[:content] if message[:role] == :user }
  end

  def tool_turn
    session = new_session
    File.write(File.join(@cwd, 'subject.txt'), 'contents')
    reply('Reading.', tool_calls: [{ name: 'read', arguments: { path: File.join(@cwd, 'subject.txt') } }])
    reply('All done.')
    prompt(session.session_id, 'hello')
    session
  end

  def reply(content, tool_calls: [])
    @built_runtimes.last.agent.provider.stub_response(content, tool_calls: tool_calls)
  end

  def job_tool_call(command)
    { name: 'bash', arguments: { command: command, run_in_background: true }.to_json }
  end

  def kill_first_job(runtime)
    jobs = runtime.agent.context[:jobs] #: Riffer::Rig::Runtime::Jobs
    jobs.kill(jobs.list.fetch(0).id)
  end

  def serve_with_max_steps(max_steps)
    hang_up
    build = lambda do |cwd, host, _servers|
      options = Riffer::Rig::Loader::Options.new(max_steps: max_steps)
      runtime = Riffer::Rig::Loader.runtime(cwd: cwd, host: host, env: @env, home: @home, options: options)
      @built_runtimes << runtime
      runtime
    end
    @agent, @connection = serve(@env, build: build)
  end

  def reply_that_starts_job
    reply('Started.', tool_calls: [job_tool_call('sleep 30')])
    reply('Waiting.')
  end

  def hold_provider
    started = Queue.new
    gate = Queue.new
    @built_runtimes.last.agent.provider.define_singleton_method(:build_request_params) do |request|
      started << true
      gate.pop
      super(request)
    end
    [started, gate]
  end

  def busy_prompt_error
    session = ready_session
    error = nil
    @built_runtimes.last.prompt('hello') { error ||= prompt_past_the_client_connection(session.session_id, 'again') }
    error
  end

  def held_prompt(session_id, text)
    thread = Thread.new { prompt_past_the_client_connection(session_id, text) }
    wait_for { thread.stop? && thread.backtrace.to_a.any? { |line| line.include?('prompt_queue.rb') } }
    thread
  end

  def prompt_past_the_client_connection(session_id, text)
    @agent.prompt(prompt_request(session_id, text))
  end

  def await_earlier_notifications
    @connection.prompt_session(prompt_request('missing', 'flush'))
  end

  def cancelled_prompt(session_id)
    reply('Slow hello.')
    started, gate = hold_provider
    response = Thread.new do
      @connection.prompt_session(prompt_request(session_id, 'hello')) { |update| @updates << update }
    end
    started.pop
    @connection.cancel_session(ACP::Types::CancelNotification.new(session_id: session_id))
    await_earlier_notifications
    gate << true
    response.value
  end

  def fail_provider_once
    provider = @built_runtimes.last.agent.provider
    provider.define_singleton_method(:stream_text) do |*|
      provider.singleton_class.remove_method(:stream_text)
      raise 'status=401'
    end
  end

  def wait_for(timeout: 5)
    deadline = Time.now + timeout
    until yield
      flunk('timed out waiting for the agent') if Time.now > deadline

      sleep 0.01
    end
  end

  def write_skill(name)
    dir = File.join(@cwd, '.agents', 'skills', name)
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, 'SKILL.md'), "---\nname: #{name}\ndescription: Skill #{name}.\n---\nDo #{name}.\n")
  end

  def write_project_rig
    FileUtils.mkdir_p(File.join(@cwd, '.riffer'))
    File.write(File.join(@cwd, '.riffer', 'rig.rb'), '')
  end

  def texts_of(updates)
    updates.filter_map do |update|
      update.content.text if update.is_a?(ACP::Types::SessionUpdate::AgentMessageChunk)
    end
  end

  def write_home_settings(settings)
    FileUtils.mkdir_p(File.join(@home, '.riffer'))
    File.write(File.join(@home, '.riffer', 'settings.json'), JSON.generate(settings))
  end

  def set_option(session_id, config_id, value)
    @connection.set_session_config_option(
      ACP::Types::SetSessionConfigOptionRequest.new(
        session_id: session_id, config_id: config_id, value: { 'value' => value }
      )
    )
  end

  def current_values(config_options)
    config_options.to_h { |option| [option.id, option.kind.current_value] }
  end

  def sent_options(updates)
    updates.grep(ACP::Types::SessionUpdate::ConfigOptionUpdate).map { |update| current_values(update.config_options) }
  end

  def http_server(name)
    { 'name' => name, 'type' => 'http', 'url' => 'https://docs.example/mcp', 'headers' => [] }
  end

  def skipped_server_warning(name)
    Riffer::Rig::ACP::Servers.warnings([ACP::Types::McpServer.from_h(http_server(name))]).first.to_s
  end

  def without_commands(updates)
    updates.grep_v(ACP::Types::SessionUpdate::AvailableCommandsUpdate)
  end

  def message_texts
    texts_of(@updates.map(&:update))
  end

  describe '.build_runtime' do
    it 'declares the client servers to the Runtime it builds' do
      host = ConfirmingHost.new
      declaration = Riffer::Rig::Mcp::Declaration.new(command: File.join(@cwd, 'mcp_stub.rb'))
      Riffer::Rig::ACP.build_runtime(@cwd, host, { 'acp-build-stub' => declaration }, env: @env, home: @home).close

      assert(host.notifications.any? { |_level, message| message.include?('acp-build-stub') })
    end
  end

  describe '.session_extensions' do
    it 'builds no extension without servers' do
      assert_empty Riffer::Rig::ACP.session_extensions({})
    end

    it 'declares each server through rig.mcp' do
      declaration = Riffer::Rig::Mcp::Declaration.new(command: 'stub', args: ['--flag'], env: { 'TOKEN' => 't' })
      registrar = Riffer::Rig::ACP.session_extensions({ 'stub' => declaration }).first.trial({})

      assert_equal({ 'stub' => declaration }, registrar.mcp_servers)
    end

    it 'adds no prompt section for a server that gives its tools up front' do
      servers = { 'stub' => Riffer::Rig::Mcp::Declaration.new(command: 'stub') }

      assert_empty Riffer::Rig::ACP.session_extensions(servers).first.trial({}).prompts
    end

    it 'defers the servers in a prompt section of their own' do
      servers = { 'stub' => Riffer::Rig::Mcp::Declaration.new(command: 'stub', defer: true) }

      assert_equal %i[acp_mcp], Riffer::Rig::ACP.session_extensions(servers).first.trial({}).prompts.keys
    end
  end

  describe '#run' do
    it 'yields the connection once the client closes stdin' do
      input, client = IO.pipe
      client.close
      yielded = nil
      Riffer::Rig::ACP.for(input: input, output: StringIO.new, env: @env, home: @home, cwd: @cwd).run do |connection|
        yielded = connection
      end

      assert_instance_of ACP::AgentConnection, yielded
    end

    it 'returns 0 once the client closes stdin' do
      input, thread, = @served.first
      input.close

      assert_equal 0, thread.join(5)&.value
    end

    it 'leaves the Runtime its build hook returned running once the client disconnects' do
      new_session
      runtime = @built_runtimes.last
      start_job(runtime, 'sleep 30')
      hang_up
      running = runtime.running_job_count
      runtime.close

      assert_equal 1, running
    end

    it 'closes a Runtime it built once the client disconnects' do
      marker = File.join(@home, 'session_end')
      record_session_end(marker)
      @agent, @connection = serve(@env)
      session = new_session
      prompt(session.session_id, 'hello')
      hang_up

      assert_equal 'close', File.read(marker)
    end

    it 'closes a Runtime it restored once the client disconnects' do
      marker = File.join(@home, 'session_end')
      session = save_session('hello')
      record_session_end(marker)
      load(session.session_id)
      prompt(session.session_id, 'again')
      hang_up

      assert_equal 'close', File.read(marker)
    end
  end

  describe '#new_session' do
    it 'warns about a client-supplied non-stdio mcpServer' do
      new_session(mcp_servers: [http_server('httpdocs')])
      warning = Riffer::Rig::ACP::Mapper.notice(skipped_server_warning('httpdocs')).content.text
      wait_for { message_texts.include?(warning) }

      assert_includes message_texts, warning
    end

    it 'declares the client stdio mcpServers to the Runtime it builds' do
      new_session(mcp_servers: [{ 'name' => 'stub', 'command' => '/bin/stub', 'args' => [], 'env' => [] }])

      assert_equal ['stub'], @servers&.keys
    end

    it 'sends the exit of a job that ends between prompts as an agent message chunk' do
      ready_session
      update = Riffer::Rig::ACP::Mapper.job_completion(ended_job(@built_runtimes.last))
      wait_for { message_texts.include?(update.content.text) }

      assert_includes message_texts, update.content.text
    end

    it 'sends nothing for a job that ends while a prompt is in flight' do
      session = ready_session
      runtime = @built_runtimes.last
      started, gate = hold_provider
      turn = Thread.new { prompt(session.session_id, 'hello') }
      started.pop
      ended_job(runtime)
      2.times { gate << true }
      texts = texts_of(turn.value.last) + message_texts

      refute(texts.any? { |text| text.include?('Background job') })
    end

    it 'returns the Runtime UUID as the sessionId' do
      session = new_session

      assert_equal @built_runtimes.last.id, session.session_id
    end

    it 'returns the config options with their current values' do
      assert_equal(
        { 'model' => 'mock/test', 'reasoning' => 'default', 'web_search' => 'off' },
        current_values(new_session.config_options)
      )
    end

    it 'gives the session a host that relays its questions' do
      new_session
      wait_for { @updates.any? }

      assert_includes @built_runtimes.last.host.capabilities, :confirm
    end

    it 'answers a failed build with its message' do
      error = invalid_env_connection.new_session(ACP::Types::NewSessionRequest.new(cwd: @cwd, mcp_servers: []))

      assert_equal 'RIFFER_MODEL: rejected', error.message
    end
  end

  describe '#prompt' do
    it 'answers an unknown session with resource not found' do
      error = @connection.prompt_session(prompt_request('missing', 'hello'))

      assert_equal ACP::RequestError::RESOURCE_NOT_FOUND, error.code
    end

    it 'streams the turn as agent message chunks' do
      session = new_session
      reply('Hi from ACP.')
      _response, updates = prompt(session.session_id, 'hello')
      text = updates
             .filter_map do |update|
               update.content.text if update.is_a?(ACP::Types::SessionUpdate::AgentMessageChunk)
             end
             .join

      assert_includes text, 'Hi from ACP'
    end

    it 'runs a slash command instead of prompting the model' do
      session = ready_session
      prompt(session.session_id, '/cost')

      assert_empty prompts_seen_by(@built_runtimes.last)
    end

    it 'passes a slash command the text after its name' do
      session = ready_session
      prompt(session.session_id, '/model mock/other')

      assert_equal 'mock/other', @built_runtimes.last.model
    end

    it 'streams the turn a slash command starts' do
      write_skill('tidy')
      session = ready_session
      reply('Tidied.')
      _response, updates = prompt(session.session_id, '/skill:tidy')

      assert_includes texts_of(updates).join, 'Tidied.'
    end

    it 'ends a completed turn with end_turn' do
      session = new_session
      reply('Hi from ACP.')
      response, = prompt(session.session_id, 'hello')

      assert_equal 'end_turn', response.stop_reason
    end

    it 'ends a slash command that runs no turn with end_turn' do
      session = ready_session
      response, = prompt(session.session_id, '/cost')

      assert_equal 'end_turn', response.stop_reason
    end

    it 'completes a tool call after reporting it' do
      session = new_session
      File.write(File.join(@cwd, 'subject.txt'), 'contents')
      reply('Reading.', tool_calls: [{ name: 'read', arguments: { path: File.join(@cwd, 'subject.txt') } }])
      reply('All done.')
      _response, updates = prompt(session.session_id, 'read it')
      tool_updates = updates.map { |update| update.class.name.to_s.split('::').last }.grep(/\AToolCall/)

      assert_equal %w[ToolCall ToolCallUpdate], tool_updates
    end

    it 'runs a tool call without asking the client for permission' do
      session = new_session
      File.write(File.join(@cwd, 'subject.txt'), 'contents')
      reply('Reading.', tool_calls: [{ name: 'read', arguments: { path: File.join(@cwd, 'subject.txt') } }])
      reply('All done.')
      prompt(session.session_id, 'read it')

      assert_empty @permissions
    end

    it 'ends a tool-call turn with end_turn' do
      session = new_session
      File.write(File.join(@cwd, 'subject.txt'), 'contents')
      reply('Reading.', tool_calls: [{ name: 'read', arguments: { path: File.join(@cwd, 'subject.txt') } }])
      reply('All done.')
      response, = prompt(session.session_id, 'read it')

      assert_equal 'end_turn', response.stop_reason
    end

    it 'sends the commands a /reload changes' do
      session = ready_session
      write_home_command('hello')
      _response, updates = prompt(session.session_id, '/reload')

      assert_includes sent_commands(updates), 'hello'
    end

    it 'sends the commands an automatic reload changes' do
      session = ready_session
      write_home_command('hello')
      reply('Hi from ACP.')
      _response, updates = prompt(session.session_id, 'hello')

      assert_includes sent_commands(updates), 'hello'
    end

    it 'sends no commands after a reload that leaves them unchanged' do
      session = ready_session
      _response, updates = prompt(session.session_id, '/reload')

      assert_empty sent_commands(updates)
    end

    it 'sends the config options a slash command changes' do
      session = ready_session
      _response, updates = prompt(session.session_id, '/reasoning high')

      assert_equal [{ 'model' => 'mock/test', 'reasoning' => 'high', 'web_search' => 'off' }], sent_options(updates)
    end

    it 'sends the config options a /reload changes' do
      session = ready_session
      write_home_settings(reasoning: 'low')
      _response, updates = prompt(session.session_id, '/reload')

      assert_equal [{ 'model' => 'mock/test', 'reasoning' => 'low', 'web_search' => 'off' }], sent_options(updates)
    end

    it 'sends no config options after a prompt that leaves them unchanged' do
      session = ready_session
      _response, updates = prompt(session.session_id, '/cost')

      assert_empty sent_options(updates)
    end

    it 'answers a prompt on a Runtime busy elsewhere with an invalid request error' do
      assert_equal ACP::RequestError::INVALID_REQUEST, busy_prompt_error.code
    end

    it 'tells the client to wait for or cancel the prompt running on a busy Runtime' do
      assert_includes busy_prompt_error.message, 'wait for it to finish or cancel it'
    end

    it 'answers a prompt on a closed session with the runtime error' do
      session = ready_session
      @built_runtimes.last.close
      error = @connection.prompt_session(prompt_request(session.session_id, 'hello'))

      assert_includes error.message, 'closed'
    end

    it 'answers a provider error with its message' do
      session = ready_session
      fail_provider_once
      error = @connection.prompt_session(prompt_request(session.session_id, 'hello'))

      assert_equal 'status=401', error.message
    end

    it 'takes the next prompt on a session whose turn raised' do
      session = ready_session
      fail_provider_once
      @connection.prompt_session(prompt_request(session.session_id, 'hello'))
      reply('Hi again.')
      response, = prompt(session.session_id, 'hello again')

      assert_equal 'end_turn', response.stop_reason
    end

    describe 'with background jobs' do
      it 'answers a held prompt cancelled without running it when the client cancels' do
        session = ready_session
        runtime = @built_runtimes.last
        started, gate = hold_provider
        first = Thread.new { prompt_past_the_client_connection(session.session_id, 'one') }
        started.pop
        second = held_prompt(session.session_id, 'two')
        @agent.cancel(ACP::Types::CancelNotification.new(session_id: session.session_id))
        gate << true
        stops = [first, second].map { |thread| thread.join(5)&.value&.stop_reason }

        assert_equal [%w[cancelled cancelled], ['one']], [stops, prompts_seen_by(runtime)]
      ensure
        [first, second].compact.each(&:kill).each(&:join)
      end

      it 'answers a held prompt cancelled without running it after a disconnect' do
        session = ready_session
        runtime = @built_runtimes.last
        started, gate = hold_provider
        first = Thread.new { prompt_past_the_client_connection(session.session_id, 'one') }
        started.pop
        second = held_prompt(session.session_id, 'two')
        hang_up
        gate << true
        stops = [first, second].map { |thread| thread.join(5)&.value&.stop_reason }

        assert_equal [%w[end_turn cancelled], ['one']], [stops, prompts_seen_by(runtime)]
      ensure
        [first, second].compact.each(&:kill).each(&:join)
        runtime&.close
      end

      it 'does not wait after a turn that did not complete' do
        serve_with_max_steps(1)
        session = ready_session
        runtime = @built_runtimes.last
        reply('Started.', tool_calls: [job_tool_call('sleep 30')])

        response, = prompt(session.session_id, 'start it')

        assert_equal ['max_turn_requests', true], [response.stop_reason, @job_wait.waits.empty?]
      ensure
        runtime&.close
      end

      it 'does not wait after a turn with no job pending' do
        session = ready_session

        prompt(session.session_id, 'hello')

        assert_empty @job_wait.waits
      end

      it 'returns with a warning when the idle timeout passes' do
        hang_up
        @agent, @connection = serve(@env, build: @build, job_wait: Riffer::Rig::ACP::JobWait.new(timeout: 0.01))
        session = ready_session
        runtime = @built_runtimes.last
        reply_that_starts_job

        response, updates = prompt(session.session_id, 'start it')

        warning = 'no background job exited in 0.01s; returning with background jobs still pending'

        assert_equal(
          ['end_turn', true, 2, 1],
          [response.stop_reason, texts_of(updates).join.include?(warning), runtime.agent.provider.calls.size,
           runtime.running_job_count]
        )
      ensure
        runtime&.close
      end

      it 'ends cancelled when the client cancels while waiting' do
        session = ready_session
        runtime = @built_runtimes.last
        reply_that_starts_job
        turn = Thread.new { prompt(session.session_id, 'start it') }
        waited = @job_wait.waits.pop(timeout: 5)

        @connection.cancel_session(ACP::Types::CancelNotification.new(session_id: session.session_id))

        response, = turn.join(5)&.value

        assert_equal(
          [true, 'cancelled', 2, 1],
          [!waited.nil?, response&.stop_reason, runtime.agent.provider.calls.size, runtime.running_job_count]
        )
      ensure
        turn&.kill
        turn&.join
        runtime&.close
      end

      it 'leaves a pending exit for a session adopted after disconnect' do
        session = ready_session
        runtime = @built_runtimes.last
        reply_that_starts_job
        first = Thread.new { prompt_past_the_client_connection(session.session_id, 'start it') }
        waited = @job_wait.waits.pop(timeout: 5)

        hang_up
        first_stop = first.join(5)&.value&.stop_reason
        reconnect(adopt: ->(_id) { runtime })
        load(session.session_id)
        reply('Reconnected.')
        kill_first_job(runtime)
        exited = runtime.await_job_exit(timeout: 5)

        response, = prompt(session.session_id, 'again')

        assert_equal(
          [true, 'end_turn', true, 'end_turn', 3, false],
          [!waited.nil?, first_stop, exited, response.stop_reason, runtime.agent.provider.calls.size,
           runtime.pending_jobs?]
        )
      ensure
        first&.kill
        first&.join
        runtime&.close
      end

      it 'ends cancelled when the client cancels as a job exits' do
        session = ready_session
        runtime = @built_runtimes.last
        reply_that_starts_job
        cancel = ACP::Types::CancelNotification.new(session_id: session.session_id)
        @job_wait.after_wait = -> { @agent.cancel(cancel) }
        turn = Thread.new { prompt(session.session_id, 'start it') }
        waited = @job_wait.waits.pop(timeout: 5)
        kill_first_job(runtime)
        response, = turn.join(5)&.value

        assert_equal [true, 'cancelled'], [!waited.nil?, response&.stop_reason]
      ensure
        turn&.kill
        turn&.join
        runtime&.close
      end

      it 'hands the session to a second prompt while the first waits for a job' do
        session = ready_session
        runtime = @built_runtimes.last
        reply_that_starts_job
        reply('Second answered.')
        first = Thread.new { prompt_past_the_client_connection(session.session_id, 'start it') }
        waited = @job_wait.waits.pop(timeout: 5)
        second = Thread.new { prompt_past_the_client_connection(session.session_id, 'and now?') }
        first_stop = first.join(5)&.value&.stop_reason
        second_waited = @job_wait.waits.pop(timeout: 5)
        running = runtime.running_job_count
        kill_first_job(runtime)
        second_stop = second.join(5)&.value&.stop_reason

        assert_equal(
          [true, 'end_turn', true, 1, 'end_turn', ['start it', 'and now?']],
          [!waited.nil?, first_stop, !second_waited.nil?, running, second_stop, prompts_seen_by(runtime).first(2)]
        )
      ensure
        [first, second].compact.each(&:kill).each(&:join)
        runtime&.close
      end

      it 'holds a second prompt until the running turn ends' do
        session = ready_session
        runtime = @built_runtimes.last
        started, gate = hold_provider
        first = Thread.new { prompt_past_the_client_connection(session.session_id, 'one') }
        started.pop
        second = held_prompt(session.session_id, 'two')
        early = prompts_seen_by(runtime)
        2.times { gate << true }
        stops = [first, second].map { |thread| thread.join(5)&.value&.stop_reason }

        assert_equal [['one'], %w[end_turn end_turn], %w[one two]], [early, stops, prompts_seen_by(runtime)]
      ensure
        [first, second].compact.each(&:kill).each(&:join)
      end

      it 'keeps the prompt open until a job exit gets a follow-up turn' do
        session = ready_session
        runtime = @built_runtimes.last
        reply_that_starts_job
        reply('It finished.')
        turn = Thread.new { prompt(session.session_id, 'start it') }
        waited = @job_wait.waits.pop(timeout: 5)
        alive = turn.alive?
        calls_before_exit = runtime.agent.provider.calls.size
        kill_first_job(runtime)
        response, updates = turn.join(5)&.value

        assert_equal(
          [true, true, 2, 'end_turn', true, 3, true],
          [!waited.nil?, alive, calls_before_exit, response&.stop_reason,
           texts_of(updates).join.include?('It finished.'), runtime.agent.provider.calls.size,
           prompts_seen_by(runtime).any? { |text| text.include?('<background-job') }]
        )
      ensure
        turn&.kill
        turn&.join
        runtime&.close
      end

      it 'keeps waiting for a job started by a follow-up' do
        session = ready_session
        runtime = @built_runtimes.last
        reply_that_starts_job
        reply('Still waiting.', tool_calls: [job_tool_call('sleep 30')])
        reply('One finished.')
        reply('Both finished.')
        turn = Thread.new { prompt(session.session_id, 'start it') }
        waited = @job_wait.waits.pop(timeout: 5)
        kill_first_job(runtime)
        followed = @job_wait.waits.pop(timeout: 5)
        calls_before_second = runtime.agent.provider.calls.size
        alive = turn.alive?
        kill_first_job(runtime)
        response, updates = turn.join(5)&.value
        notices = prompts_seen_by(runtime).count { |text| text.include?('<background-job') }

        assert_equal(
          [true, true, 4, true, 'end_turn', 5, 2, true],
          [!waited.nil?, !followed.nil?, calls_before_second, alive, response&.stop_reason,
           runtime.agent.provider.calls.size, notices, texts_of(updates).join.include?('Both finished.')]
        )
      ensure
        turn&.kill
        turn&.join
        runtime&.close
      end
    end
  end

  describe '#load_session' do
    it 'answers an unknown session id with resource not found' do
      error = @connection.load_session(
        ACP::Types::LoadSessionRequest.new(cwd: @cwd, mcp_servers: [], session_id: 'missing')
      )

      assert_equal ACP::RequestError::RESOURCE_NOT_FOUND, error.code
    end

    it 'replays the stored messages of an adopted session' do
      session = adopt_session
      _response, updates = load(session.session_id)

      assert_equal(%w[hello Reply.], without_commands(updates).map { |update| update.content.text })
    end

    it 'sends the commands of an adopted session after its replay' do
      write_skill('tidy')
      session = adopt_session
      _response, updates = load(session.session_id)

      assert_equal %w[auth model reasoning cost skill:tidy reload trace], updates.last.available_commands.map(&:name)
    end

    it 'runs a prompt from a later connection on the adopted runtime' do
      session = adopt_session
      load(session.session_id)
      reply('Again.')
      prompt(session.session_id, 'again')

      assert_equal %w[hello again], prompts_seen_by(@built_runtimes.last)
    end

    it 'reaches the adopted runtime with a cancel from a later connection' do
      session = adopt_session
      load(session.session_id)

      assert_equal 'cancelled', cancelled_prompt(session.session_id).stop_reason
    end

    it 'sends the notifies of an adopted runtime to the later connection' do
      session = adopt_session
      @updates.clear
      load(session.session_id)
      @built_runtimes.last.host.notify('still here')
      notice = Riffer::Rig::ACP::Mapper.notice('still here').content.text
      wait_for { message_texts.include?(notice) }

      assert_includes message_texts, notice
    end

    it 'sends the job exits of an adopted runtime to the later connection' do
      session = adopt_session
      load(session.session_id)
      @updates.clear
      update = Riffer::Rig::ACP::Mapper.job_completion(ended_job(@built_runtimes.last))
      wait_for { message_texts.include?(update.content.text) }

      assert_includes message_texts, update.content.text
    end

    it 'adopts a runtime whose host is not an ACP host' do
      session = save_session('hello')
      runtime = Riffer::Rig::ACP.build_runtime(@cwd, Riffer::Rig::Hosts::Null.new, {}, env: @env, home: @home)
      reconnect(adopt: ->(_id) { runtime })
      load(session.session_id)
      runtime.agent.provider.stub_response('Again.')
      prompt(session.session_id, 'again')
      runtime.close

      assert_equal %w[again], prompts_seen_by(runtime)
    end

    it 'declares no client mcpServer on an adopted runtime' do
      session = adopt_session
      _response, updates = load(session.session_id, mcp_servers: [http_server('httpdocs')])

      assert_empty(texts_of(updates).grep(/Skipped MCP server/))
    end

    it 'restores from the store when the hook declines the session' do
      session = save_session('hello')
      reconnect(adopt: ->(_id) {})
      load(session.session_id)
      reply('Again.')
      prompt(session.session_id, 'again')

      assert_equal %w[hello], prompts_seen_by(@built_runtimes.first)
    end

    it 'asks no permission while a loaded session builds, because a client need not answer during its session/load' do
      session = save_session('first prompt')
      write_project_rig
      load(session.session_id)

      assert_empty @permissions
    end

    it 'sends a build-time notify as an update for the loaded session' do
      session = save_session('first prompt')
      FileUtils.mkdir_p(File.join(@home, '.riffer'))
      File.write(File.join(@home, '.riffer', 'rig.rb'), "raise 'broken rig'\n")
      _response, updates = load(session.session_id)

      assert(texts_of(updates).any? { |text| text.include?('broken rig') })
    end

    it 'warns about a client-supplied non-stdio mcpServer of a loaded session' do
      session = save_session('first prompt')
      _response, updates = load(session.session_id, mcp_servers: [http_server('httpdocs')])
      warning = Riffer::Rig::ACP::Mapper.notice(skipped_server_warning('httpdocs'))

      assert_includes texts_of(updates), warning.content.text
    end

    it 'declares the client stdio mcpServers to the Runtime it restores' do
      session = save_session('first prompt')
      stub = { 'name' => 'acp-load-stub', 'command' => File.join(@cwd, 'mcp_stub.rb'), 'args' => [], 'env' => [] }
      _response, updates = load(session.session_id, mcp_servers: [stub])

      assert(texts_of(updates).any? { |text| text.include?('MCP server acp-load-stub failed to register') })
    end

    it 'replays the stored messages of a loaded session in order' do
      session = tool_turn

      _response, updates = load(session.session_id)

      replay = without_commands(updates).map do |update|
        text = update.is_a?(ACP::Types::SessionUpdate::ToolCall) ? update.name : update.content.text
        [update.class.name.split('::').last, text]
      end

      assert_equal(
        [['UserMessageChunk', 'hello'], ['AgentMessageChunk', 'Reading.'],
         ['ToolCall', 'read'], ['AgentMessageChunk', 'All done.']],
        replay
      )
    end

    it 'sends the commands of a restored session after its replay' do
      write_skill('tidy')
      session = save_session('first prompt')
      _response, updates = load(session.session_id)

      assert_equal %w[auth model reasoning cost skill:tidy reload trace], updates.last.available_commands.map(&:name)
    end

    it 'continues the conversation after a load' do
      session = tool_turn
      load(session.session_id)
      prompt(session.session_id, 'again')

      assert_equal 2, @built_runtimes.last.agent.provider.calls.size
    end

    it 'relays a question of the loaded session to the client' do
      session = save_session('first prompt')
      load(session.session_id)
      write_project_rig
      prompt(session.session_id, 'again')

      assert_equal [session.session_id], @permissions.map(&:session_id)
    end

    it 'returns the config options with the values the session was saved with' do
      session = save_session('first prompt')
      set_option(session.session_id, 'model', 'mock/other')
      response, = load(session.session_id)

      assert_equal(
        { 'model' => 'mock/other', 'reasoning' => 'default', 'web_search' => 'off' },
        current_values(response.config_options)
      )
    end

    it 'answers a failed load with its message' do
      error = invalid_env_connection.load_session(
        ACP::Types::LoadSessionRequest.new(cwd: @cwd, mcp_servers: [], session_id: 'any')
      )

      assert_equal 'RIFFER_MODEL: rejected', error.message
    end
  end

  describe '#change_session_config_option' do
    it 'answers an unknown session with resource not found' do
      assert_equal ACP::RequestError::RESOURCE_NOT_FOUND, set_option('missing', 'model', 'mock/other').code
    end

    it 'answers a refused change with an invalid params error saying why' do
      error = set_option(new_session.session_id, 'mode', 'code')

      assert_equal [ACP::RequestError::INVALID_PARAMS, 'Unknown config option: mode'], [error.code, error.message]
    end

    it 'answers with every config option' do
      response = set_option(new_session.session_id, 'model', 'mock/other')

      assert_equal(
        { 'model' => 'mock/other', 'reasoning' => 'default', 'web_search' => 'off' },
        current_values(response.config_options)
      )
    end

    it 'runs the next prompt on the new model' do
      session = new_session
      set_option(session.session_id, 'model', 'mock/other')
      reply('Hi.')
      prompt(session.session_id, 'hello')

      assert_equal 'other', @built_runtimes.last.agent.provider.calls.last[:model]
    end

    it 'keeps the running turn on its model' do
      session = new_session
      reply('Slow hello.')
      started, gate = hold_provider
      turn = Thread.new { prompt(session.session_id, 'hello') }
      started.pop
      set_option(session.session_id, 'model', 'mock/other')
      model = @built_runtimes.last.model
      gate << true
      turn.join

      assert_equal 'mock/test', model
    end

    it 'does not save the model to the settings' do
      set_option(new_session.session_id, 'model', 'mock/other')

      refute_path_exists File.join(@home, '.riffer', 'settings.json')
    end

    it 'answers a failed change with its message' do
      Riffer::Rig::Providers.register(:globex_broken) { raise Riffer::ArgumentError, 'globex is unusable' }
      error = set_option(new_session.session_id, 'model', 'globex_broken/m')
      Riffer::Rig::Providers.unregister(:globex_broken)

      assert_equal 'globex is unusable', error.message
    end
  end

  describe '#list_sessions' do
    it 'lists the saved sessions of the cwd' do
      first = save_session('first prompt')
      second = save_session('second prompt')

      response = @connection.list_sessions(ACP::Types::ListSessionsRequest.new(cwd: @cwd))

      assert_equal [first.session_id, second.session_id].sort, response.sessions.map(&:session_id).sort
    end

    it 'titles a listed session with its first prompt' do
      session = save_session("first prompt\nsecond line")

      response = @connection.list_sessions(ACP::Types::ListSessionsRequest.new(cwd: @cwd))
      listed = response.sessions.find { |info| info.session_id == session.session_id }

      assert_equal 'first prompt', listed&.title
    end

    it 'stamps a listed session with its last update' do
      session = save_session('first prompt')

      response = @connection.list_sessions(ACP::Types::ListSessionsRequest.new(cwd: @cwd))
      listed = response.sessions.find { |info| info.session_id == session.session_id }

      assert(Time.iso8601(listed&.updated_at.to_s))
    end

    it 'lists the saved sessions of every cwd when the request names none' do
      session = save_session('first prompt')

      response = @connection.list_sessions(ACP::Types::ListSessionsRequest.new)

      assert_includes response.sessions.map(&:session_id), session.session_id
    end

    it 'answers a failed listing with its message' do
      error = invalid_env_connection.list_sessions(ACP::Types::ListSessionsRequest.new(cwd: @cwd))

      assert_equal 'RIFFER_MODEL: rejected', error.message
    end
  end

  describe '#cancel' do
    it 'ignores a cancel for an unknown session' do
      assert_nil @agent.cancel(ACP::Types::CancelNotification.new(session_id: 'missing'))
    end

    it 'takes the next prompt after a cancel with none running' do
      session = new_session
      @agent.cancel(ACP::Types::CancelNotification.new(session_id: session.session_id))
      response, = prompt(session.session_id, 'hello')

      assert_equal 'end_turn', response.stop_reason
    end

    it 'ends a turn the client cancelled with cancelled' do
      assert_equal 'cancelled', cancelled_prompt(new_session.session_id).stop_reason
    end
  end

  describe '#session_created' do
    it 'sends nothing for a session it never created' do
      assert_nil @agent.session_created(ACP::Types::NewSessionResponse.new(session_id: 'missing'))
    end

    it 'sends the runtime commands as available_commands_update' do
      write_skill('tidy')
      new_session
      wait_for do
        @updates.any? do |notification|
          notification.update.is_a?(ACP::Types::SessionUpdate::AvailableCommandsUpdate)
        end
      end
      update = @updates.find do |notification|
        notification.update.is_a?(ACP::Types::SessionUpdate::AvailableCommandsUpdate)
      end

      assert_equal %w[auth model reasoning cost skill:tidy reload trace], update.update.available_commands.map(&:name)
    end
  end

  describe 'namespace' do
    it 'references no Riffer::Rig constant outside the public host API' do
      assert_empty rig_constants_outside('ACP') - %w[
        Command::INVOCATION
        Env
        Env::Invalid
        Events::_Event
        Events::AfterToolCall
        Events::CommandOutput
        Events::JobExit
        Events::TurnEnd
        Extension
        Hosts::_Host
        Hosts::NonInteractive
        Hosts::Null
        Loader
        Mcp::Declaration
        Mcp::Deferral
        Runtime
        Runtime::BusyError
        Runtime::ContextUpdate::MARKER
        Runtime::DEFAULT_REASONING_LABEL
        Runtime::ErrorMessage
        Runtime::JOB_IDLE_TIMEOUT
        Runtime::JobCompletion
        Runtime::JobNotification::MARKER
        Runtime::StopReason::INTERRUPT_CANCELLED
        Runtime::StopReason::STOPPED_WITHOUT_COMPLETING
        Stores::Header
        VERSION
      ]
    end
  end
end
