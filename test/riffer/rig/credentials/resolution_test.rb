# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Credentials::Resolution do
  it 'is frozen' do
    resolution = Riffer::Rig::Credentials::Resolution.new(values: { api_key: 'sk-1' }, missing: [])

    assert_predicate resolution, :frozen?
  end
end
