# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Events::CommandOutput do
  it 'is frozen once built' do
    event = Riffer::Rig::Events::CommandOutput.new('log', 'three commits')

    assert_predicate event, :frozen?
  end
end
