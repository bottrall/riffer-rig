# frozen_string_literal: true

module Riffer::Rig::Mcp::Registry
  extend self

  # @rbs self.@mutex: Thread::Mutex
  # @rbs self.@store: Hash[String, Riffer::Rig::Mcp::Registration]

  @mutex = Mutex.new
  @store = {} #: Hash[String, Riffer::Rig::Mcp::Registration]

  # @rbs name: String
  # @rbs endpoint: String
  # @rbs headers: Hash[String, String]
  # @rbs return: Riffer::Rig::Mcp::Registration
  def register(name:, endpoint:, headers:)
    registration = Riffer::Rig::Mcp::Registration.new(name: name, endpoint: endpoint, headers: headers)
    replaced = @mutex.synchronize do
      previous = @store[name]
      @store[name] = registration
      previous
    end
    replaced&.retire!
    registration
  end

  # @rbs name: String
  # @rbs return: void
  def unregister(name)
    removed = @mutex.synchronize { @store.delete(name) }
    removed&.retire!
  end

  # @rbs return: Hash[String, Riffer::Rig::Mcp::Registration]
  def registrations
    @mutex.synchronize { @store.dup.freeze }
  end
end
