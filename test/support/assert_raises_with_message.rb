# frozen_string_literal: true

require 'minitest'

module Minitest::Assertions
  def assert_raises_with_message(klass, message, &)
    assert_equal(message, assert_raises(klass, &).message)
  end
end
