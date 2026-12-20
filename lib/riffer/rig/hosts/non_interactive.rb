# frozen_string_literal: true

module Riffer::Rig::Hosts::NonInteractive
  # @rbs (?String? _question, ?options: Array[String]?, ?secret: bool) -> String?
  def ask(_question = nil, options: nil, secret: false)
    nil
  end

  # @rbs (?String? _question) -> bool
  def confirm?(_question = nil)
    false
  end

  # @rbs (?String? _label) ?{ () -> void } -> void
  def progress(_label = nil, &block)
    block&.call
  end
end
