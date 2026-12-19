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
