# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Events::SessionStart do
  it 'is frozen once built' do
    event = Riffer::Rig::Events::SessionStart.new('abc123', :reload)

    assert_predicate event, :frozen?
  end
end
