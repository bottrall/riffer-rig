# frozen_string_literal: true

require 'bundler/setup'
require 'simplecov'

SimpleCov.start do
  enable_coverage :branch
  cover 'lib/**/*.rb'
  minimum_coverage branch: 100
end
