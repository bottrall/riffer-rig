# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Events::Notify do
  it 'is frozen once built' do
    event = Riffer::Rig::Events::Notify.new('saved', :info)

    assert_predicate event, :frozen?
  end
end
