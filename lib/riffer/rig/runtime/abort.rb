# frozen_string_literal: true

class Riffer::Rig::Runtime::Abort
  class Signal < StandardError
    # @rbs *: untyped
    # @rbs return: bot
    def exception(*)
      throw Signal
    end
  end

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
        catch(Signal) { Thread.handle_interrupt(Signal => :on_blocking, &) }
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
    catch(Signal) { Thread.handle_interrupt(Signal => :immediate) { Thread.pass } }
  end
end
