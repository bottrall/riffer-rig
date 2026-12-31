# frozen_string_literal: true

require 'acp/sdk'

class Riffer::Rig::ACP::ConfigOptions
  MODEL = 'model' #: String
  REASONING = 'reasoning' #: String

  # @rbs @runtime: Riffer::Rig::Runtime
  # @rbs @starting_model: String
  # @rbs @queued: Hash[String, String]
  # @rbs @turns: Integer
  # @rbs @announced: Array[Hash[String, untyped]]
  # @rbs @lock: Thread::Mutex

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs return: void
  def initialize(runtime)
    @runtime = runtime
    @starting_model = runtime.model
    @queued = {}
    @turns = 0
    @announced = []
    @lock = Mutex.new
  end

  # @rbs return: Array[::ACP::Types::SessionConfigOption]
  def announce
    @lock.synchronize do
      options = current_options
      @announced = options.map(&:to_h)
      options
    end
  end

  # @rbs return: bool
  def changed?
    @lock.synchronize { current_options.map(&:to_h) != @announced }
  end

  # @rbs id: String
  # @rbs value: String
  # @rbs return: String?
  def change(id, value)
    refusal = refusal_of(id, value)
    return refusal if refusal

    @lock.synchronize do
      @queued = value == active_value(id) ? @queued.except(id) : @queued.merge(id => value)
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

  # @rbs id: String
  # @rbs value: String
  # @rbs return: String?
  def refusal_of(id, value)
    case id
    when MODEL then @runtime.prepare_model(value, host: Riffer::Rig::Hosts::Null.new)
    when REASONING then "#{value} is not one of: #{levels.join(', ')}" unless levels.include?(value)
    else "Unknown config option: #{id}"
    end
  end

  # @rbs return: void
  def apply_queued
    return if @turns.positive? || @runtime.busy?

    model = @queued[MODEL]
    level = @queued[REASONING]
    @queued = {}
    @runtime.model = model if model
    @runtime.reasoning = level if level
  end

  # @rbs id: String
  # @rbs return: String
  def active_value(id)
    id == MODEL ? @runtime.model : active_level
  end

  # @rbs return: Array[::ACP::Types::SessionConfigOption]
  def current_options
    model = @queued.fetch(MODEL) { @runtime.model }
    level = @queued.fetch(REASONING) { active_level }
    [
      select(
        MODEL,
        'Model',
        ::ACP::Types::SessionConfigOptionCategory::MODEL,
        model,
        @runtime.models | [@starting_model, model]
      ),
      select(REASONING, 'Reasoning', ::ACP::Types::SessionConfigOptionCategory::THOUGHT_LEVEL, level, levels)
    ]
  end

  # @rbs return: String
  def active_level
    @runtime.reasoning || Riffer::Rig::Runtime::DEFAULT_REASONING_LABEL
  end

  # @rbs return: Array[String]
  def levels
    accepted = Riffer::Agent::Config::REASONING_LEVELS.map(&:to_s)
    accepted.include?(active_level) ? accepted : [active_level, *accepted]
  end

  # @rbs id: String
  # @rbs name: String
  # @rbs category: String
  # @rbs current: String
  # @rbs values: Array[String]
  # @rbs return: ::ACP::Types::SessionConfigOption
  def select(id, name, category, current, values)
    ::ACP::Types::SessionConfigOption.new(
      id: id,
      name: name,
      category: category,
      kind: ::ACP::Types::SessionConfigOption::Kind::Select.new(
        current_value: current,
        options: values.map { |value| ::ACP::Types::SessionConfigSelectOption.new(value: value, name: value) }
      )
    )
  end
end
