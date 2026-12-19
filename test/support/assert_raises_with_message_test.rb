# frozen_string_literal: true

require 'test_helper'

describe '#assert_raises_with_message' do
  def failure_message(klass, message, &)
    assert_raises(Minitest::Assertion) { assert_raises_with_message(klass, message, &) }.message
  end

  it 'fails when nothing is raised' do
    assert_equal 'ArgumentError expected but nothing was raised.', failure_message(ArgumentError, 'bad') { nil }
  end

  it 'fails when the message differs' do
    message = failure_message(ArgumentError, 'bad') { raise ArgumentError, 'worse' }

    assert_equal "Expected: \"bad\"\n  Actual: \"worse\"", message
  end

  it 'passes when the class and message match' do
    assert_raises_with_message(ArgumentError, 'bad') { raise ArgumentError, 'bad' }
  end
end
