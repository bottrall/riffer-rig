# frozen_string_literal: true

class Riffer::Rig::Runtime::Abort
  class Signal < Exception; end

  SHIELD = { Signal => :never }.freeze #: Hash[singleton(Exception), Symbol]

  # @rbs @mutex: Thread::Mutex
  # @rbs @thread: Thread?

  # @rbs return: void
  def initialize
    @mutex = Mutex.new
    @thread = nil
  end

  # @rbs &: () -> Riffer::Agent::Response
  # @rbs return: Riffer::Agent::Response?
  def window(&)
    Thread.handle_interrupt(SHIELD) do
      arm(Thread.current)
      begin
        Thread.handle_interrupt(Signal => :on_blocking, &)
      rescue Signal
        nil
      ensure
        arm(nil)
        discard_pending
      end
    end
  end

  # @rbs return: void
  def fire
    @mutex.synchronize do
      @thread&.raise(Signal)
      @thread = nil
    end
  end

  private

  # @rbs thread: Thread?
  # @rbs return: void
  def arm(thread)
    @mutex.synchronize { @thread = thread }
  end

  # @rbs return: void
  def discard_pending
    Thread.handle_interrupt(Signal => :immediate) { Thread.pass }
  rescue Signal
    nil
  end
end
