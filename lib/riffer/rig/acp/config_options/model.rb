# frozen_string_literal: true

require 'acp/sdk'

class Riffer::Rig::ACP::ConfigOptions::Model
  # @rbs @runtime: Riffer::Rig::Runtime
  # @rbs @starting: String

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs return: void
  def initialize(runtime)
    @runtime = runtime
    @starting = runtime.model
  end

  # @rbs return: String
  def id = 'model'

  # @rbs return: String
  def name = 'Model'

  # @rbs return: String
  def category = ::ACP::Types::SessionConfigOptionCategory::MODEL

  # @rbs return: String
  def active = @runtime.model

  # @rbs return: Array[String]
  def values = @runtime.models | [@starting, active]

  # @rbs value: String
  # @rbs return: String?
  def refusal(value)
    @runtime.prepare_model(value, host: Riffer::Rig::Hosts::Null.new)
  end

  # @rbs value: String
  # @rbs return: void
  def apply(value)
    @runtime.model = value
  end
end
