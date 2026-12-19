# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Events::SessionEnd do
  it 'serializes its type and fields' do
    event = Riffer::Rig::Events::SessionEnd.new(:exit)

    assert_equal({ type: :session_end, reason: :exit }, event.to_h)
  end
end
