# frozen_string_literal: true

module Riffer::Rig::Runtime::Usage
  extend self

  # @rbs messages: Array[Riffer::Messages::Base]
  # @rbs return: Riffer::Providers::TokenUsage?
  def sum(messages)
    total(messages.filter_map { |message| message.token_usage if message.is_a?(Riffer::Messages::Assistant) })
  end

  # @rbs usages: Array[Riffer::Providers::TokenUsage?]
  # @rbs return: Riffer::Providers::TokenUsage?
  def total(usages)
    first, *rest = usages.compact
    first && rest.sum(first)
  end
end
