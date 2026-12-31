# frozen_string_literal: true

require 'test_helper'
require 'acp/sdk'

describe Riffer::Rig::ACP::ConfigOptions::Reasoning do
  def option(**)
    Riffer::Rig::ACP::ConfigOptions::Reasoning.new(Riffer::Rig::Runtime.new('mock/test', **))
  end

  def levels
    Riffer::Agent::Config::REASONING_LEVELS.map(&:to_s)
  end

  describe '#values' do
    it 'starts with the default while no level is set' do
      assert_equal ['default', *levels], option.values
    end

    it 'is the levels alone once one is set' do
      assert_equal levels, option(reasoning: 'high').values
    end
  end

  describe '#refusal' do
    it 'names the values it accepts' do
      assert_equal "turbo is not one of: #{levels.join(', ')}", option(reasoning: 'high').refusal('turbo')
    end
  end
end
