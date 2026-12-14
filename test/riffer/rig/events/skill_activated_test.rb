# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Events::SkillActivated do
  it 'is frozen once built' do
    event = Riffer::Rig::Events::SkillActivated.new('review')

    assert_predicate event, :frozen?
  end
end
