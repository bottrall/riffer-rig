# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Events::SessionStart do
  it 'serializes its type and fields' do
    event = Riffer::Rig::Events::SessionStart.new('abc123', :new)

    assert_equal({ type: :session_start, id: 'abc123', reason: :new }, event.to_h)
  end
end
