# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::ACP::ConfigOptions::Listed do
  before do
    @option = Class.new do
      include Riffer::Rig::ACP::ConfigOptions::Listed

      def values = %w[one two]
    end.new
  end

  describe '#refusal' do
    it 'names the values it lists' do
      assert_equal 'three is not one of: one, two', @option.refusal('three')
    end

    it 'accepts a value it lists' do
      assert_nil @option.refusal('two')
    end
  end
end
