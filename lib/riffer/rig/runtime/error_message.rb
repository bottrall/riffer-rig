# frozen_string_literal: true

module Riffer::Rig::Runtime::ErrorMessage
  extend self

  # @rbs error: StandardError
  # @rbs return: String
  def of(error)
    detail = body_message(error)
    detail && !error.message.include?(detail) ? "#{error.message}: #{detail}" : error.message
  end

  private

  # @rbs error: StandardError
  # @rbs return: String?
  def body_message(error)
    message = field(field(sdk_body(error), :error), :message)
    case message
    when String then message
    end
  end

  # @rbs value: top?
  # @rbs key: Symbol
  # @rbs return: top?
  def field(value, key)
    case value
    when Hash then value[key]
    end
  end

  # @rbs error: StandardError
  # @rbs return: top?
  def sdk_body(error)
    if defined?(::Anthropic::Errors::APIStatusError) && error.is_a?(::Anthropic::Errors::APIStatusError)
      return error.body
    end

    error.body if defined?(::OpenAI::Errors::APIStatusError) && error.is_a?(::OpenAI::Errors::APIStatusError)
  end
end
