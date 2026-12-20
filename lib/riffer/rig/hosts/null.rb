# frozen_string_literal: true

class Riffer::Rig::Hosts::Null
  include Riffer::Rig::Hosts::NonInteractive

  # @rbs return: Set[Symbol]
  def capabilities
    Set.new.freeze
  end

  # @rbs (?String? _message, ?level: Symbol) -> void
  def notify(_message = nil, level: :info)
    nil
  end
end
