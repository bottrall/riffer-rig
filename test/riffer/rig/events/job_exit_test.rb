# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Events::JobExit do
  it 'serializes its type and the completion it reports' do
    completion = Riffer::Rig::Runtime::JobCompletion.new(
      job_id: 'a1b2c3d4',
      command: 'make test',
      exit_status: 1,
      signal: nil,
      duration: 2.5,
      output_path: '/tmp/a1b2c3d4',
      tail: 'FAIL'
    )

    assert_equal(
      {
        type: :job_exit,
        job_id: 'a1b2c3d4',
        command: 'make test',
        exit_status: 1,
        signal: nil,
        duration: 2.5,
        output_path: '/tmp/a1b2c3d4'
      },
      Riffer::Rig::Events::JobExit.new(completion).to_h
    )
  end
end
