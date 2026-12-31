# frozen_string_literal: true

require 'acp/sdk'

class Riffer::Rig::ACP::ConfigOptions::Reasoning
  include Riffer::Rig::ACP::ConfigOptions::Listed

  # @rbs @runtime: Riffer::Rig::Runtime

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs return: void
  def initialize(runtime)
    @runtime = runtime
  end

  # @rbs return: String
  def id = 'reasoning'

  # @rbs return: String
  def name = 'Reasoning'

  # @rbs return: String
  def category = ::ACP::Types::SessionConfigOptionCategory::THOUGHT_LEVEL

  # @rbs return: String
  def active = @runtime.reasoning || Riffer::Rig::Runtime::DEFAULT_REASONING_LABEL

  # @rbs return: Array[String]
  def values
    levels = Riffer::Agent::Config::REASONING_LEVELS.map(&:to_s)
    levels.include?(active) ? levels : [active, *levels]
  end

  # @rbs value: String
  # @rbs return: void
  def apply(value)
    @runtime.reasoning = value
  end
end
