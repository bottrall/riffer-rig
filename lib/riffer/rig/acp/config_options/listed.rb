# frozen_string_literal: true

# @rbs module-self Riffer::Rig::ACP::ConfigOptions::_Option
module Riffer::Rig::ACP::ConfigOptions::Listed
  # @rbs value: String
  # @rbs return: String?
  def refusal(value)
    "#{value} is not one of: #{values.join(', ')}" unless values.include?(value)
  end
end
