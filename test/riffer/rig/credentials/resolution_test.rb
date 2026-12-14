# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Credentials::Resolution do
  it 'is frozen once built' do
    event = Riffer::Rig::Credentials::Resolution.new(values: {}, missing: [])

    assert_predicate event, :frozen?
  end
end
