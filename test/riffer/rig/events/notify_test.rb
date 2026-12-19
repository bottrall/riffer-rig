# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Events::Notify do
  it 'serializes its type and fields' do
    event = Riffer::Rig::Events::Notify.new('Reloaded.', :info)

    assert_equal({ type: :notify, message: 'Reloaded.', level: :info }, event.to_h)
  end
end
