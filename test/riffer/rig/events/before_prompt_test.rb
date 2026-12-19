# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Events::BeforePrompt do
  it 'serializes its type and fields' do
    event = Riffer::Rig::Events::BeforePrompt.new('hello')

    assert_equal({ type: :before_prompt, text: 'hello' }, event.to_h)
  end
end
