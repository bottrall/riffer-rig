# frozen_string_literal: true

require 'acp/sdk'

class Riffer::Rig::ACP::ConfigOptions::NativeTool
  include Riffer::Rig::ACP::ConfigOptions::Listed

  ON = 'on' #: String
  OFF = 'off' #: String

  # @rbs @runtime: Riffer::Rig::Runtime
  # @rbs @tool: Symbol

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs tool: Symbol
  # @rbs return: void
  def initialize(runtime, tool)
    @runtime = runtime
    @tool = tool
  end

  # @rbs return: String
  def id = @tool.to_s

  # @rbs return: String
  def name = id.tr('_', ' ').capitalize

  # @rbs return: String
  def category = ::ACP::Types::SessionConfigOptionCategory::MODEL_CONFIG

  # @rbs return: String
  def active = @runtime.native_tool?(@tool) ? ON : OFF

  # @rbs return: Array[String]
  def values = [OFF, ON]

  # @rbs value: String
  # @rbs return: void
  def apply(value)
    @runtime.switch_native_tool(@tool, value == ON)
  end
end
