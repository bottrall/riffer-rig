# frozen_string_literal: true

require 'test_helper'
require 'fileutils'
require_relative '../../../support/answering_host'
require_relative '../../../support/sdk_fake'

describe Riffer::Rig::Runtime::ModelSetup do
  before do
    @saved_endpoint = Riffer.config.azure.endpoint
    @saved_key = Riffer.config.gemini.api_key
    @home = Dir.mktmpdir
    @auth_path = File.join(@home, 'auth.json')
  end

  after do
    Riffer.config.azure.endpoint = @saved_endpoint
    Riffer.config.gemini.api_key = @saved_key
    FileUtils.remove_entry(@home)
  end

  def credentials(model, known: {}, host: Riffer::Rig::Hosts::Null.new, env: {}, sdk: SdkFake.new)
    Riffer::Rig::Runtime::ModelSetup.credentials(
      model,
      known: known,
      host: host,
      env: Riffer::Rig::Env.new(env),
      auth_path: @auth_path,
      settings_path: File.join(@home, 'settings.json'),
      sdk: sdk
    )
  end

  describe '.credentials' do
    it 'refuses a model without a known provider' do
      assert_equal Riffer::Rig::Settings::ModelOptions.rejection('sonnet'), credentials('sonnet')
    end

    it 'needs nothing for a provider without a setup' do
      assert_equal({ gemini: { api_key: 'held' } }, credentials('mock/test', known: { gemini: { api_key: 'held' } }))
    end

    describe 'for a provider with an SDK gem' do
      before do
        Riffer::Rig::Providers.register(:globex_sdk, setup: { fields: [], sdk: ['globex', '~> 1.0'] }) do
          Riffer::Providers::Mock
        end
      end

      after { Riffer::Rig::Providers.unregister(:globex_sdk) }

      it 'refuses when the gem is missing' do
        assert_equal 'globex is not installed', credentials('globex_sdk/m', sdk: SdkFake.new('globex is not installed'))
      end

      it 'ensures the gem' do
        sdk = SdkFake.new
        credentials('globex_sdk/m', sdk: sdk)

        assert_equal [['globex', '~> 1.0']], sdk.ensured
      end
    end

    it 'does not ask for credentials it already knows' do
      host = AnsweringHost.new('sk-new')
      credentials('gemini/gem-2.5-pro', known: { gemini: { api_key: 'held' } }, host: host)

      assert_empty host.asked
    end

    it 'refuses when the host cannot ask' do
      assert_equal 'Not switching to gemini/gem-2.5-pro: gemini has no api_key (GEMINI_API_KEY); set it in the ' \
                   'environment or run riffer interactively to paste it ' \
                   '(create one at https://aistudio.google.com/app/apikey)',
                   credentials('gemini/gem-2.5-pro')
    end

    it 'refuses a provider missing one of its required fields' do
      assert_equal 'Not switching to azure/gpt-5: azure has no endpoint (AZURE_OPENAI_ENDPOINT); ' \
                   'set it in the environment or run riffer interactively to paste it ' \
                   '(create one at https://portal.azure.com)',
                   credentials('azure/gpt-5', known: { azure: { api_key: 'held' } })
    end

    it 'asks the given host for a missing credential' do
      host = AnsweringHost.new('sk-new')
      credentials('gemini/gem-2.5-pro', host: host)

      refute_empty host.asked
    end

    it 'adds the resolved fields to the ones it already knows' do
      known = { gemini: { api_key: 'held' }, azure: { api_key: 'held' } }

      assert_equal(
        { gemini: { api_key: 'held' }, azure: { api_key: 'held', endpoint: 'https://azure.test' } },
        credentials('azure/gpt-5', known: known, env: { 'AZURE_OPENAI_ENDPOINT' => 'https://azure.test' })
      )
    end
  end
end
