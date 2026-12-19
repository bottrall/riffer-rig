# frozen_string_literal: true

require_relative 'terminal_pty'

class HeldTurns
  def initialize
    @started = Queue.new
    @released = Queue.new
  end

  def hold(runtime)
    started = @started
    released = @released
    runtime.agent.provider.define_singleton_method(:stream_text) do |*args, **options, &block|
      started << true
      released.pop(timeout: TerminalPty::TIMEOUT_SECONDS)
      super(*args, **options, &block)
    end
  end

  def await_start
    @started.pop(timeout: TerminalPty::TIMEOUT_SECONDS)
  end

  def release
    @released << true
  end
end
