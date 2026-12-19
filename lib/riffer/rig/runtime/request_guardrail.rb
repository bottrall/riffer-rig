# frozen_string_literal: true

class Riffer::Rig::Runtime::RequestGuardrail < Riffer::Guardrail
  # @rbs @hooks: Riffer::Rig::Runtime::Hooks

  # @rbs hooks: Riffer::Rig::Runtime::Hooks
  # @rbs return: void
  def initialize(hooks:)
    super()
    @hooks = hooks
  end

  # @rbs messages: Array[Riffer::Messages::Base]
  # @rbs context: untyped
  # @rbs return: Riffer::Guardrails::Result
  def process_input(messages, context:)
    verdict = Thread.handle_interrupt(Riffer::Rig::Runtime::Abort::SHIELD) { @hooks.before_request(messages) }
    return block(verdict.reason) if verdict.is_a?(Riffer::Rig::Runtime::Blocked)

    verdict.equal?(messages) ? pass(messages) : transform(verdict.dup)
  end
end
