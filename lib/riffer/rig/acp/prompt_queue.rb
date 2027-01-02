# frozen_string_literal: true

class Riffer::Rig::ACP::PromptQueue
  # @rbs @lock: Thread::Mutex
  # @rbs @advanced: Thread::ConditionVariable
  # @rbs @line: Array[Object]
  # @rbs @cancels: Integer

  # @rbs return: void
  def initialize
    @lock = Mutex.new
    @advanced = ConditionVariable.new
    @line = []
    @cancels = 0
  end

  # @rbs &: (^() -> Symbol?) -> ::ACP::Types::PromptResponse
  # @rbs return: ::ACP::Types::PromptResponse
  def enter
    place = Object.new
    cancels = @lock.synchronize do
      @line << place
      @cancels
    end
    begin
      @lock.synchronize { @advanced.wait(@lock) until @line.first.equal?(place) }
      yield -> { interruption(cancels) }
    ensure
      leave(place)
    end
  end

  # @rbs return: void
  def cancel
    @lock.synchronize { @cancels += 1 }
  end

  private

  # @rbs cancels: Integer
  # @rbs return: Symbol?
  def interruption(cancels)
    @lock.synchronize do
      next :cancelled if @cancels != cancels

      :superseded if @line.size > 1
    end
  end

  # @rbs place: Object
  # @rbs return: void
  def leave(place)
    @lock.synchronize do
      @line.delete(place)
      @advanced.broadcast
    end
  end
end
