# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Events::BeforePrompt do
  it 'is frozen once built' do
    event = Riffer::Rig::Events::BeforePrompt.new('hello')

    assert_predicate event, :frozen?
  end
end
