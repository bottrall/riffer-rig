# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Events::AfterResponse do
  it 'is frozen once built' do
    event = Riffer::Rig::Events::AfterResponse.new(Riffer::Messages::Assistant.new('done'))

    assert_predicate event, :frozen?
  end
end
