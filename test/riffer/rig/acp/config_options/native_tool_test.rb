# frozen_string_literal: true

require 'test_helper'
require 'acp/sdk'

describe Riffer::Rig::ACP::ConfigOptions::NativeTool do
  before do
    @runtime = Riffer::Rig::Runtime.new('mock/test')
    @option = Riffer::Rig::ACP::ConfigOptions::NativeTool.new(@runtime, :web_search)
  end

  it 'reads as words in its name' do
    assert_equal 'Web search', @option.name
  end

  it 'is off until the tool is switched on' do
    assert_equal 'off', @option.active
  end

  it 'switches the tool on' do
    @option.apply('on')

    assert_equal 'on', @option.active
  end

  it 'switches the tool off' do
    @option.apply('on')
    @option.apply('off')

    assert_equal 'off', @option.active
  end

  it 'refuses a value other than on and off' do
    assert_equal 'maybe is not one of: off, on', @option.refusal('maybe')
  end
end
