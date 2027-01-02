# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::ACP::PromptQueue do
  before do
    @queue = Riffer::Rig::ACP::PromptQueue.new
    @release = Queue.new
    @threads = [] #: Array[Thread]
  end

  after do
    @threads.each(&:kill).each(&:join)
  end

  def running
    entered = Queue.new
    thread = Thread.new do
      @queue.enter do |interruption|
        entered << interruption
        @release.pop
      end
    end
    @threads << thread
    [thread, entered.pop(timeout: 5)]
  end

  def held
    entered = Queue.new
    thread = Thread.new { @queue.enter { |interruption| entered << interruption.call } }
    @threads << thread
    Thread.pass until thread.stop?
    [thread, entered]
  end

  describe '#enter' do
    it 'holds a second prompt until the first leaves' do
      running
      thread, entered = held
      early = entered.size
      @release << true
      thread.join(5)

      assert_equal [0, 1], [early, entered.size]
    end

    it 'lets the next prompt in after one raises' do
      entered = Queue.new
      thread = Thread.new do
        @queue.enter { raise 'boom' }
      rescue RuntimeError
        @queue.enter { entered << true }
      end
      @threads << thread
      thread.join(5)

      assert_equal 1, entered.size
    end

    it 'reports no interruption to a lone prompt' do
      _thread, interruption = running

      assert_nil interruption.call
    end
  end

  describe '#cancel' do
    it 'leaves a prompt that enters afterwards alone' do
      @queue.cancel
      _thread, interruption = running

      assert_nil interruption.call
    end

    it 'interrupts the running prompt' do
      _thread, interruption = running
      @queue.cancel

      assert_equal :cancelled, interruption.call
    end

    it 'interrupts a held prompt' do
      running
      _thread, entered = held
      @queue.cancel
      @release << true

      assert_equal :cancelled, entered.pop(timeout: 5)
    end
  end

  describe 'with a prompt held' do
    it 'tells the running prompt it is superseded' do
      _thread, interruption = running
      held

      assert_equal :superseded, interruption.call
    end
  end
end
