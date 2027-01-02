# frozen_string_literal: true

require 'acp/sdk'
require 'time'

class Riffer::Rig::ACP
  AGENT_NAME = 'riffer' #: String
  AGENT_TITLE = 'Riffer' #: String

  SESSION_EXTENSION = 'acp' #: String

  # @rbs @input: IO
  # @rbs @output: IO
  # @rbs @env: Riffer::Rig::Env | Riffer::Rig::Env::Invalid
  # @rbs @home: String
  # @rbs @cwd: String
  # @rbs @build: ^(String, Riffer::Rig::Hosts::_Host, Hash[String, Riffer::Rig::Mcp::Declaration]) -> Riffer::Rig::Runtime
  # @rbs @adopt: (^(String) -> Riffer::Rig::Runtime?)?
  # @rbs @client: ::ACP::AgentConnection::Client?
  # @rbs @sessions: Hash[String, Riffer::Rig::Runtime]
  # @rbs @hosts: Hash[String, Riffer::Rig::ACP::Host]
  # @rbs @config_options: Hash[String, Riffer::Rig::ACP::ConfigOptions]
  # @rbs @queues: Hash[String, Riffer::Rig::ACP::PromptQueue]
  # @rbs @disconnected: bool
  # @rbs @job_wait: Riffer::Rig::ACP::JobWait
  # @rbs @owned: Array[Riffer::Rig::Runtime]
  # @rbs @lock: Thread::Mutex

  # @rbs input: IO
  # @rbs output: IO
  # @rbs env: Riffer::Rig::Env | Riffer::Rig::Env::Invalid
  # @rbs home: String
  # @rbs cwd: String
  # @rbs build: (^(String, Riffer::Rig::Hosts::_Host, Hash[String, Riffer::Rig::Mcp::Declaration]) -> Riffer::Rig::Runtime)?
  # @rbs adopt: (^(String) -> Riffer::Rig::Runtime?)?
  # @rbs return: Riffer::Rig::ACP
  def self.for(input:, output:, env:, home:, cwd:, build: nil, adopt: nil)
    new(input: input, output: output, env: env, home: home, cwd: cwd, build: build, adopt: adopt)
  end

  # @rbs cwd: String
  # @rbs host: Riffer::Rig::Hosts::_Host
  # @rbs servers: Hash[String, Riffer::Rig::Mcp::Declaration]
  # @rbs env: Riffer::Rig::Env | Riffer::Rig::Env::Invalid
  # @rbs home: String
  # @rbs return: Riffer::Rig::Runtime
  def self.build_runtime(cwd, host, servers, env:, home:)
    Riffer::Rig::Loader.runtime(
      cwd: cwd, host: host, env: env, home: home, extra_extensions: session_extensions(servers)
    )
  end

  # @rbs servers: Hash[String, Riffer::Rig::Mcp::Declaration]
  # @rbs return: Array[Riffer::Rig::Extension]
  def self.session_extensions(servers)
    return [] if servers.empty?

    extension = Riffer::Rig::Extension.new(SESSION_EXTENSION) do |rig|
      servers.each { |name, server| rig.mcp(name, **server.to_h) }
      Riffer::Rig::Mcp::Deferral.register(rig, :acp_mcp, servers.select { |_name, server| server.defer }.keys)
    end
    [extension]
  end

  # @rbs input: IO
  # @rbs output: IO
  # @rbs env: Riffer::Rig::Env | Riffer::Rig::Env::Invalid
  # @rbs home: String
  # @rbs cwd: String
  # @rbs build: (^(String, Riffer::Rig::Hosts::_Host, Hash[String, Riffer::Rig::Mcp::Declaration]) -> Riffer::Rig::Runtime)?
  # @rbs adopt: (^(String) -> Riffer::Rig::Runtime?)?
  # @rbs job_wait: Riffer::Rig::ACP::JobWait
  # @rbs return: void
  def initialize(input:, output:, env:, home:, cwd:, build: nil, adopt: nil, job_wait: Riffer::Rig::ACP::JobWait.new)
    @input = input
    @output = output
    @env = env
    @home = home
    @cwd = cwd
    @build = build || lambda do |cwd, host, servers|
      own(self.class.build_runtime(cwd, host, servers, env: @env, home: @home))
    end
    @adopt = adopt
    @client = nil
    @sessions = {}
    @hosts = {}
    @config_options = {}
    @queues = Hash.new { |queues, id| queues[id] = Riffer::Rig::ACP::PromptQueue.new }
    @disconnected = false
    @job_wait = job_wait
    @owned = []
    @lock = Mutex.new
  end

  # @rbs &: ? (::ACP::AgentConnection) -> void
  # @rbs return: Integer
  def run
    connection = ::ACP::AgentConnection.new(
      transport: ::ACP::Transport::Stdio.new(input: @input, output: @output),
      capabilities: ::ACP::Types::AgentCapabilities.new(
        load_session: true,
        session_capabilities: ::ACP::Types::SessionCapabilities.new(list: ::ACP::Types::SessionListCapabilities.new)
      ),
      agent_info: ::ACP::Types::Implementation.new(name: AGENT_NAME, version: Riffer::Rig::VERSION, title: AGENT_TITLE)
    ) do |client|
      @client = client
      self
    end
    connection.start.join
    @lock.synchronize { @disconnected = true }
    yield connection if block_given?
    0
  ensure
    @lock.synchronize { @owned.dup }.each do |runtime|
      runtime.cancel
      runtime.close
    end
  end

  # @rbs request: ::ACP::Types::NewSessionRequest
  # @rbs return: (::ACP::Types::NewSessionResponse | ::ACP::RequestError)
  def new_session(request)
    host = Riffer::Rig::ACP::Host.new(client: client)
    servers = declarations(request.mcp_servers, host)
    runtime = announcing_job_exits(@build.call(request.cwd, host, servers), host)
    @lock.synchronize { @hosts[runtime.id] = host }
    ::ACP::Types::NewSessionResponse.new(session_id: runtime.id, config_options: register(runtime.id, runtime))
  rescue StandardError => e
    internal_error(e)
  end

  # @rbs request: ::ACP::Types::PromptRequest
  # @rbs return: (::ACP::Types::PromptResponse | ::ACP::RequestError)
  def prompt(request)
    runtime = session(request.session_id)
    return ::ACP::RequestError.resource_not_found unless runtime

    queue(request.session_id).enter do |queued|
      interruption = -> { @lock.synchronize { @disconnected } ? :disconnected : queued.call }
      if %i[cancelled disconnected].include?(interruption.call)
        next response(Riffer::Rig::Runtime::StopReason::INTERRUPT_CANCELLED)
      end

      answer(runtime, request, &interruption)
    end
  rescue Riffer::Rig::Runtime::BusyError
    ::ACP::RequestError.new(
      code: ::ACP::RequestError::INVALID_REQUEST,
      message: 'a prompt is already running on this session; wait for it to finish or cancel it'
    )
  rescue StandardError => e
    internal_error(e)
  end

  # @rbs request: ::ACP::Types::LoadSessionRequest
  # @rbs return: (::ACP::Types::LoadSessionResponse | ::ACP::RequestError)
  def load_session(request)
    host = Riffer::Rig::ACP::Host.new(client: client)
    loader = Riffer::Rig::Loader.new(cwd: request.cwd, host: host, env: @env, home: @home)
    runtime = adopted(request.session_id) || resumed(loader, request, host)
    return ::ACP::RequestError.resource_not_found unless runtime

    host.session_id = request.session_id
    config_options = register(request.session_id, runtime)
    loader.messages(request.session_id)
          .filter_map { |message| Riffer::Rig::ACP::Mapper.replay_of(message) }
          .each { |update| client.update(request.session_id, update) }
    client.available_commands(request.session_id, available_commands(runtime))
    ::ACP::Types::LoadSessionResponse.new(config_options: config_options)
  rescue StandardError => e
    internal_error(e)
  end

  # @rbs request: ::ACP::Types::SetSessionConfigOptionRequest
  # @rbs return: (::ACP::Types::SetSessionConfigOptionResponse | ::ACP::RequestError)
  def change_session_config_option(request)
    options = @lock.synchronize { @config_options.fetch(request.session_id, nil) }
    return ::ACP::RequestError.resource_not_found unless options

    refusal = options.change(request.config_id, request.value.to_h['value'].to_s)
    return ::ACP::RequestError.new(code: ::ACP::RequestError::INVALID_PARAMS, message: refusal) if refusal

    ::ACP::Types::SetSessionConfigOptionResponse.new(config_options: options.announce)
  rescue StandardError => e
    internal_error(e)
  end

  # @rbs request: ::ACP::Types::ListSessionsRequest
  # @rbs return: (::ACP::Types::ListSessionsResponse | ::ACP::RequestError)
  def list_sessions(request)
    loader = Riffer::Rig::Loader.new(
      cwd: request.cwd || @cwd,
      host: Riffer::Rig::Hosts::Null.new,
      env: @env,
      home: @home
    )
    headers = request.cwd ? loader.list : loader.list(all: true)
    sessions = headers.map { |header| Riffer::Rig::ACP::Mapper.session_info(header) }
    ::ACP::Types::ListSessionsResponse.new(sessions: sessions)
  rescue StandardError => e
    internal_error(e)
  end

  # @rbs notification: ::ACP::Types::CancelNotification
  # @rbs return: void
  def cancel(notification)
    runtime = session(notification.session_id)
    return unless runtime

    queue(notification.session_id).cancel
    runtime.cancel
  end

  # @rbs response: ::ACP::Types::NewSessionResponse
  # @rbs return: void
  def session_created(response)
    id = response.session_id
    # @type var found: [Riffer::Rig::ACP::Host?, Riffer::Rig::Runtime?]
    found = @lock.synchronize { [@hosts[id], @sessions[id]] }
    host, runtime = found
    return unless host && runtime

    host.session_id = id
    client.available_commands(id, available_commands(runtime))
  end

  private

  # @rbs return: ::ACP::AgentConnection::Client
  def client
    @client or raise 'ACP agent used before ::ACP::AgentConnection.start built it'
  end

  # @rbs id: String
  # @rbs return: Riffer::Rig::Runtime?
  def session(id)
    @lock.synchronize { @sessions[id] }
  end

  # @rbs id: String
  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs return: Array[::ACP::Types::SessionConfigOption]
  def register(id, runtime)
    options = Riffer::Rig::ACP::ConfigOptions.new(runtime)
    @lock.synchronize do
      @sessions[id] = runtime
      @config_options[id] = options
    end
    options.announce
  end

  # @rbs id: String
  # @rbs options: Riffer::Rig::ACP::ConfigOptions
  # @rbs return: void
  def announce_config_options(id, options)
    client.update(id, ::ACP::Types::SessionUpdate::ConfigOptionUpdate.new(config_options: options.announce))
  end

  # @rbs error: StandardError
  # @rbs return: ::ACP::RequestError
  def internal_error(error)
    ::ACP::RequestError.new(code: ::ACP::RequestError::INTERNAL_ERROR, message: Riffer::Rig::Runtime::ErrorMessage.of(error))
  end

  # @rbs id: String
  # @rbs return: Riffer::Rig::ACP::PromptQueue
  def queue(id)
    @lock.synchronize { @queues[id] }
  end

  # @rbs stop_reason: Symbol
  # @rbs return: ::ACP::Types::PromptResponse
  def response(stop_reason)
    ::ACP::Types::PromptResponse.new(stop_reason: Riffer::Rig::ACP::Mapper.stop_reason_of(stop_reason))
  end

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs request: ::ACP::Types::PromptRequest
  # @rbs &interruption: () -> Symbol?
  # @rbs return: ::ACP::Types::PromptResponse
  def answer(runtime, request, &interruption)
    id = request.session_id
    options = @lock.synchronize { @config_options.fetch(id) }
    commands_before = available_commands(runtime).to_set(&:to_h)
    first = run_turn(id, options) do |emit|
      dispatch(runtime, Riffer::Rig::ACP::Mapper.prompt_text(request.prompt), &emit)
    end
    stop_reason = follow_up_jobs(runtime, id, first, options, &interruption)
    reloaded = available_commands(runtime)
    client.available_commands(id, reloaded) unless reloaded.to_set(&:to_h) == commands_before
    announce_config_options(id, options) if options.changed?
    response(stop_reason)
  end

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs text: String
  # @rbs &: (::Riffer::StreamEvents::Base | Riffer::Rig::Events::_Event) -> void
  # @rbs return: void
  def dispatch(runtime, text, &)
    command = Riffer::Rig::Command::INVOCATION.match(text)
    command ? runtime.run_command(command[1].to_s, command[2].to_s, &) : runtime.prompt(text, &)
  end

  # @rbs id: String
  # @rbs options: Riffer::Rig::ACP::ConfigOptions
  # @rbs &: (^(::Riffer::StreamEvents::Base | Riffer::Rig::Events::_Event) -> void) -> void
  # @rbs return: Symbol
  def run_turn(id, options)
    stop_reason = :completed
    emit = lambda do |event|
      case event
      when Riffer::Rig::Events::TurnEnd then stop_reason = event.stop_reason
      end
      update = Riffer::Rig::ACP::Mapper.update_for(event)
      client.update(id, update) if update
    end
    options.during_turn { yield emit }
    stop_reason
  end

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs id: String
  # @rbs stop_reason: Symbol
  # @rbs options: Riffer::Rig::ACP::ConfigOptions
  # @rbs &interruption: () -> Symbol?
  # @rbs return: Symbol
  def follow_up_jobs(runtime, id, stop_reason, options, &interruption)
    return stop_reason unless stop_reason == :completed && runtime.pending_jobs?

    case @job_wait.call(runtime, &interruption)
    when :exited
      followed = run_turn(id, options) { |emit| cancellable_follow_up(runtime, interruption, &emit) }
      follow_up_jobs(runtime, id, followed, options, &interruption)
    when :cancelled then Riffer::Rig::Runtime::StopReason::INTERRUPT_CANCELLED
    when :timeout
      announce_job_timeout(id)
      stop_reason
    else stop_reason
    end
  end

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs interruption: ^() -> Symbol?
  # @rbs &: (::Riffer::StreamEvents::Base | Riffer::Rig::Events::_Event) -> void
  # @rbs return: void
  def cancellable_follow_up(runtime, interruption)
    runtime.follow_up do |event|
      case event
      when Riffer::Rig::Events::JobExit then runtime.cancel if interruption.call == :cancelled
      end
      yield event
    end
  end

  # @rbs id: String
  # @rbs return: void
  def announce_job_timeout(id)
    message = "no background job exited in #{@job_wait.timeout}s; returning with background jobs still pending"
    client.update(id, Riffer::Rig::ACP::Mapper.notice(message))
  end

  # @rbs id: String
  # @rbs return: Riffer::Rig::Runtime?
  def adopted(id)
    runtime = @adopt&.call(id)
    case (host = runtime&.host&.host)
    when Riffer::Rig::ACP::Host then host.client = client
    end
    runtime
  end

  # @rbs loader: Riffer::Rig::Loader
  # @rbs request: ::ACP::Types::LoadSessionRequest
  # @rbs host: Riffer::Rig::ACP::Host
  # @rbs return: Riffer::Rig::Runtime?
  def resumed(loader, request, host)
    runtime = loader.resume(
      request.session_id,
      extra_extensions: self.class.session_extensions(declarations(request.mcp_servers, host))
    )
    runtime && own(announcing_job_exits(runtime, host))
  end

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs return: Riffer::Rig::Runtime
  def own(runtime)
    @lock.synchronize { @owned << runtime }
    runtime
  end

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs host: Riffer::Rig::ACP::Host
  # @rbs return: Riffer::Rig::Runtime
  def announcing_job_exits(runtime, host)
    runtime.on_job_exit do |completion|
      host.update(Riffer::Rig::ACP::Mapper.job_completion(completion)) unless runtime.busy?
    end
    runtime
  end

  # @rbs servers: Array[::ACP::Types::McpServer::t]
  # @rbs host: Riffer::Rig::ACP::Host
  # @rbs return: Hash[String, Riffer::Rig::Mcp::Declaration]
  def declarations(servers, host)
    Riffer::Rig::ACP::Servers.warnings(servers).each { |warning| host.notify(warning, level: :warning) }
    Riffer::Rig::ACP::Servers.declarations(servers)
  end

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs return: Array[::ACP::Types::AvailableCommand]
  def available_commands(runtime)
    runtime.commands.map do |command|
      ::ACP::Types::AvailableCommand.new(name: command.name, description: command.description)
    end
  end
end
