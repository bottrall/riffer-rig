# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'

TEST_HOME = Dir.mktmpdir('riffer-test-home') #: String
ENV['HOME'] = TEST_HOME
at_exit { FileUtils.remove_entry(TEST_HOME) }

require 'minitest/autorun'
require 'minitest/spec'
require 'riffer/rig'
require 'support/assert_raises_with_message'
require 'support/test_order'
require 'support/test_order_reporter'

Minitest.register_plugin(TestOrder) if ENV.key?('TEST_ORDER_REPORT')
