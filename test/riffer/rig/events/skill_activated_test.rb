# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Events::SkillActivated do
  it 'serializes its type and fields' do
    event = Riffer::Rig::Events::SkillActivated.new('review')

    assert_equal({ type: :skill_activated, name: 'review' }, event.to_h)
  end
end
