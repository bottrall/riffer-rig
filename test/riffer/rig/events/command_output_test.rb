# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Events::CommandOutput do
  it 'serializes its type and fields' do
    event = Riffer::Rig::Events::CommandOutput.new('cost', '$0.01')

    assert_equal({ type: :command_output, command: 'cost', text: '$0.01' }, event.to_h)
  end
end
