# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Events::JobExit do
  it 'is frozen once built' do
    completion = Riffer::Rig::Runtime::JobCompletion.new(
      job_id: 'abc123',
      command: 'true',
      exit_status: 0,
      signal: nil,
      duration: 1.5,
      output_path: '/tmp/riffer-rig-job-test',
      tail: ''
    )
    event = Riffer::Rig::Events::JobExit.new(completion)

    assert_predicate event, :frozen?
  end
end
