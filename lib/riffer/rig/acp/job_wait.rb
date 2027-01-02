# frozen_string_literal: true

class Riffer::Rig::ACP::JobWait
  POLL_SECONDS = 0.1 #: Float

  private_constant :POLL_SECONDS

  # @rbs @clock: ^() -> Float

  # @dynamic timeout
  attr_reader :timeout #: Numeric

  # @rbs timeout: Numeric
  # @rbs clock: ^() -> Float
  # @rbs return: void
  def initialize(
    timeout: Riffer::Rig::Runtime::JOB_IDLE_TIMEOUT,
    clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
  )
    @timeout = timeout
    @clock = clock
    freeze
  end

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs &: () -> Symbol?
  # @rbs return: Symbol
  def call(runtime)
    deadline = @clock.call + timeout
    loop do
      remaining = deadline - @clock.call
      return :timeout unless remaining.positive?

      exited = runtime.await_job_exit(timeout: [remaining, POLL_SECONDS].min)
      interruption = yield
      return interruption if interruption
      return :drained unless runtime.pending_jobs?
      return :exited if exited
    end
  end
end
