# frozen_string_literal: true

require 'test_helper'

class WaitingRuntime
  attr_reader :timeouts

  def initialize(exits: [], pending: true)
    @exits = exits.dup
    @pending = pending
    @timeouts = []
  end

  def await_job_exit(timeout: nil)
    @timeouts << timeout
    @exits.shift || false
  end

  def pending_jobs?
    @pending
  end
end

describe Riffer::Rig::ACP::JobWait do
  def wait(runtime, ticks:, &interruption)
    times = ticks.dup
    job_wait = Riffer::Rig::ACP::JobWait.new(timeout: 10, clock: -> { times.shift.to_f })
    job_wait.call(runtime, &interruption || -> {})
  end

  describe '#call' do
    it 'gives up once the timeout passes' do
      assert_equal :timeout, wait(WaitingRuntime.new, ticks: [0, 10])
    end

    it 'returns the interruption ahead of an exit' do
      result = wait(WaitingRuntime.new(exits: [true]), ticks: [0, 0]) { :cancelled }

      assert_equal :cancelled, result
    end

    it 'stops once no job is pending' do
      assert_equal :drained, wait(WaitingRuntime.new(pending: false), ticks: [0, 0, 10])
    end

    it 'waits in short slices' do
      runtime = WaitingRuntime.new(exits: [true])
      wait(runtime, ticks: [0, 0])

      assert_equal [0.1], runtime.timeouts
    end

    it 'waits no longer than the time left' do
      runtime = WaitingRuntime.new(exits: [true])
      wait(runtime, ticks: [0, 9.95])

      assert_in_delta 0.05, runtime.timeouts.first
    end

    it 'waits again until a job exits' do
      runtime = WaitingRuntime.new(exits: [false, true])

      result = wait(runtime, ticks: [0, 1, 2, 10])

      assert_equal [:exited, 2], [result, runtime.timeouts.size]
    end
  end
end
