# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Events::SessionEnd do
  it 'is frozen once built' do
    event = Riffer::Rig::Events::SessionEnd.new(:close)

    assert_predicate event, :frozen?
  end
end
