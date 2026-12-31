# frozen_string_literal: true

require 'test_helper'
require 'acp/sdk'
require_relative '../../../../support/answering_host'

describe Riffer::Rig::ACP::ConfigOptions::Model do
  describe '#values' do
    it 'is the active model when the settings list none' do
      assert_equal %w[mock/test], Riffer::Rig::ACP::ConfigOptions::Model.new(Riffer::Rig::Runtime.new('mock/test')).values
    end

    it 'lists the settings models, the one the session started with and the active one' do
      runtime = Riffer::Rig::Runtime.new('mock/test', settings: { models: %w[mock/one mock/two] })
      option = Riffer::Rig::ACP::ConfigOptions::Model.new(runtime)
      runtime.model = 'mock/other'

      assert_equal %w[mock/one mock/two mock/test mock/other], option.values
    end
  end

  describe '#refusal' do
    it 'says why the model cannot be used' do
      option = Riffer::Rig::ACP::ConfigOptions::Model.new(Riffer::Rig::Runtime.new('mock/test'))

      assert_equal Riffer::Rig::Settings::ModelOptions.rejection('sonnet'), option.refusal('sonnet')
    end

    it 'never asks the client for credentials, because it is waiting for this answer' do
      host = AnsweringHost.new('sk-new')
      Dir.mktmpdir do |home|
        runtime = Riffer::Rig::Runtime.new(
          'mock/test',
          host: host,
          env: Riffer::Rig::Env.new({}),
          auth_path: File.join(home, 'auth.json'),
          settings_path: File.join(home, 'settings.json')
        )
        Riffer::Rig::ACP::ConfigOptions::Model.new(runtime).refusal('gemini/gem-2.5-pro')
      end

      assert_empty host.asked
    end

    it 'accepts a model it does not list' do
      option = Riffer::Rig::ACP::ConfigOptions::Model.new(Riffer::Rig::Runtime.new('mock/test'))

      assert_nil option.refusal('mock/other')
    end
  end
end
