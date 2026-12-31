# frozen_string_literal: true

require 'acp/sdk'

class Riffer::Rig::ACP::ConfigOptions
  # @rbs @runtime: Riffer::Rig::Runtime
  # @rbs @model: Riffer::Rig::ACP::ConfigOptions::Model
  # @rbs @reasoning: Riffer::Rig::ACP::ConfigOptions::Reasoning
  # @rbs @queued: Hash[String, [Riffer::Rig::ACP::ConfigOptions::_Option, String]]
  # @rbs @turns: Integer
  # @rbs @announced: Array[Hash[String, untyped]]
  # @rbs @lock: Thread::Mutex

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs return: void
  def initialize(runtime)
    @runtime = runtime
    @model = Riffer::Rig::ACP::ConfigOptions::Model.new(runtime)
    @reasoning = Riffer::Rig::ACP::ConfigOptions::Reasoning.new(runtime)
    @queued = {}
    @turns = 0
    @announced = []
    @lock = Mutex.new
  end

  # @rbs return: Array[::ACP::Types::SessionConfigOption]
  def announce
    @lock.synchronize do
      selects = options.map { |option| select(option) }
      @announced = selects.map(&:to_h)
      selects
    end
  end

  # @rbs return: bool
  def changed?
    @lock.synchronize { options.map { |option| select(option).to_h } != @announced }
  end

  # @rbs id: String
  # @rbs value: String
  # @rbs return: String?
  def change(id, value)
    option = @lock.synchronize { options.find { |offered| offered.id == id } }
    return "Unknown config option: #{id}" unless option

    refusal = option.refusal(value)
    return refusal if refusal

    @lock.synchronize do
      queued = [option, value] #: [Riffer::Rig::ACP::ConfigOptions::_Option, String]
      @queued = value == option.active ? @queued.except(id) : @queued.merge(id => queued)
      apply_queued
    end
    nil
  end

  # @rbs &: () -> void
  # @rbs return: void
  def during_turn
    @lock.synchronize do
      apply_queued
      @turns += 1
    end
    begin
      yield
    ensure
      @lock.synchronize do
        @turns -= 1
        apply_queued
      end
    end
  end

  private

  # @rbs return: Array[Riffer::Rig::ACP::ConfigOptions::_Option]
  def options
    tools = @runtime.native_tools(current(@model)).map do |tool|
      Riffer::Rig::ACP::ConfigOptions::NativeTool.new(@runtime, tool)
    end
    [@model, @reasoning, *tools]
  end

  # @rbs option: Riffer::Rig::ACP::ConfigOptions::_Option
  # @rbs return: String
  def current(option)
    _option, value = @queued.fetch(option.id) { [option, option.active] }
    value
  end

  # @rbs return: void
  def apply_queued
    return if @turns.positive? || @runtime.busy?

    changes = @queued.values
    @queued = {}
    changes.each { |option, value| option.apply(value) }
  end

  # @rbs option: Riffer::Rig::ACP::ConfigOptions::_Option
  # @rbs return: ::ACP::Types::SessionConfigOption
  def select(option)
    value = current(option)
    ::ACP::Types::SessionConfigOption.new(
      id: option.id,
      name: option.name,
      category: option.category,
      kind: ::ACP::Types::SessionConfigOption::Kind::Select.new(
        current_value: value,
        options: (option.values | [value]).map do |offered|
          ::ACP::Types::SessionConfigSelectOption.new(value: offered, name: offered)
        end
      )
    )
  end
end
