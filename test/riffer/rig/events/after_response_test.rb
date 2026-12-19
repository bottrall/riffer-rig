# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Events::AfterResponse do
  let(:reply) { Riffer::Messages::Assistant.new('Done.') }

  it 'serializes its type and fields' do
    event = Riffer::Rig::Events::AfterResponse.new(reply)

    assert_equal({ type: :after_response, message: reply }, event.to_h)
  end
end
