# frozen_string_literal: true

require 'test_helper'
require 'fileutils'
require 'json'
require_relative '../../../support/answering_host'
require_relative '../../../support/sdk_fake'

describe Riffer::Rig::Commands::Model do
  def secret_env_vars
    %w[
      ANTHROPIC_API_KEY OPENAI_API_KEY GEMINI_API_KEY OPENROUTER_API_KEY
      AZURE_OPENAI_ENDPOINT AZURE_OPENAI_API_KEY AWS_BEARER_TOKEN_BEDROCK
    ]
  end

  before do
    @saved_env = secret_env_vars.to_h { |name| [name, ENV.fetch(name, nil)] }
    secret_env_vars.each { |name| ENV[name] = nil }
    @saved_keys = { openai: Riffer.config.openai.api_key, gemini: Riffer.config.gemini.api_key }
    @home = Dir.mktmpdir
    @auth_path = File.join(@home, 'auth.json')
    @settings_path = File.join(@home, 'settings.json')
  end

  after do
    @saved_env.each { |name, value| ENV[name] = value }
    @saved_keys.each do |provider, key|
      Riffer.config.public_send(provider).api_key = key
    end
    FileUtils.remove_entry(@home)
  end

  def new_runtime(**)
    Riffer::Rig::Runtime.new('mock/test', auth_path: @auth_path, settings_path: @settings_path, **)
  end

  def command_events(runtime, args)
    events = []
    runtime.run_command('model', args) { |event| events << event }
    events
  end

  def model_events(runtime, args, sdk: SdkFake.new)
    events = []
    ctx = Riffer::Rig::Command::Context.new(
      'model',
      args,
      runtime: runtime,
      host: runtime.host,
      settings: {},
      emit: ->(event) { events << event },
      turn: ->(_text) {}
    )
    Riffer::Rig::Commands::Model.command(settings_path: @settings_path, sdk: sdk).call(ctx)
    events + runtime.host.drain
  end

  def output(text)
    Riffer::Rig::Events::CommandOutput.new('model', text)
  end

  def write_home_settings(data)
    FileUtils.mkdir_p(File.dirname(@settings_path))
    File.write(@settings_path, JSON.generate(data))
  end

  def saved_settings
    return {} unless File.file?(@settings_path)

    JSON.parse(File.read(@settings_path))
  end

  def malform(path)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, '{"reasoning":"low",}')
  end

  def malformed(path)
    Riffer::Rig::Events::Notify.new("#{path} is not valid JSON at line 1 column 20", :error)
  end

  it 'reports the current model without arguments' do
    assert_equal [output('Model: mock/test')], command_events(new_runtime, '')
  end

  describe 'save' do
    it 'reports a malformed settings file instead of the save' do
      malform(@settings_path)

      assert_equal([malformed(@settings_path)], command_events(new_runtime, '--save'))
    end

    it 'saves the current model to the home settings' do
      write_home_settings(model: 'gemini/gem-2.5-pro', reasoning: 'high')
      command_events(new_runtime, '--save')

      assert_equal 'mock/test', saved_settings['model']
    end

    it 'reports the saved model' do
      assert_equal([output("Saved mock/test to #{@settings_path}")], command_events(new_runtime, '--save'))
    end
  end

  it 'rejects a bare name with the providers in the command output' do
    assert_equal(
      [output(
        'Use /model provider/name, with a provider from: ' \
        'alibaba, amazon_bedrock, anthropic, anthropic_vertex, azure, deepseek, gemini, google_cloud, ' \
        'hugging_face, minimax, mistral, moonshot, ollama, openai, openrouter, vercel, xai, zai'
      )],
      command_events(new_runtime, 'sonnet')
    )
  end

  it 'keeps the model after rejecting a bare name' do
    runtime = new_runtime
    command_events(runtime, 'sonnet')

    assert_equal 'mock/test', runtime.model
  end

  it 'rejects an unknown provider with the providers in the command output' do
    assert_equal(
      [output(
        'Use /model provider/name, with a provider from: ' \
        'alibaba, amazon_bedrock, anthropic, anthropic_vertex, azure, deepseek, gemini, google_cloud, ' \
        'hugging_face, minimax, mistral, moonshot, ollama, openai, openrouter, vercel, xai, zai'
      )],
      command_events(new_runtime, 'acme/fast')
    )
  end

  describe 'switching to a provider whose SDK gem is missing' do
    before do
      Riffer::Rig::Providers.register(:globex_sdk, setup: { fields: [], sdk: ['globex', '~> 1.0'] }) do
        Riffer::Providers::Mock
      end
    end

    after { Riffer::Rig::Providers.unregister(:globex_sdk) }

    it 'notifies of the refusal' do
      assert_equal(
        [Riffer::Rig::Events::Notify.new('globex is not installed', :error)],
        model_events(new_runtime, 'globex_sdk/m', sdk: SdkFake.new('globex is not installed'))
      )
    end

    it 'keeps the model' do
      runtime = new_runtime
      model_events(runtime, 'globex_sdk/m', sdk: SdkFake.new('globex is not installed'))

      assert_equal 'mock/test', runtime.model
    end
  end

  it 'does not save when the switch is refused' do
    runtime = new_runtime
    command_events(runtime, 'openai/gpt-5 --save')

    assert_nil saved_settings['model']
  end

  it 'switches to a provider whose credentials the user enters when asked' do
    runtime = new_runtime(host: AnsweringHost.new('sk-new'))
    command_events(runtime, 'gemini/gem-2.5-pro')

    assert_equal 'gemini/gem-2.5-pro', runtime.model
  end

  it 'switches the Runtime model' do
    runtime = new_runtime
    command_events(runtime, 'mock/other')

    assert_equal 'mock/other', runtime.model
  end

  it 'saves a new model after switching' do
    runtime = new_runtime(credentials: { gemini: { api_key: 'stored' } })
    command_events(runtime, 'gemini/gem-2.5-pro --save')

    assert_equal 'gemini/gem-2.5-pro', saved_settings['model']
  end

  it 'reports a malformed settings file next to the new model' do
    malform(@settings_path)

    assert_equal(
      [output('Model switched to mock/other'), malformed(@settings_path)],
      command_events(new_runtime, 'mock/other --save')
    )
  end

  it 'reports the switch and the save to the new model' do
    assert_equal(
      [output("Model switched to mock/other and saved to #{@settings_path}")],
      command_events(new_runtime, 'mock/other --save')
    )
  end

  it 'reports the switch to the new model' do
    assert_equal([output('Model switched to mock/other')], command_events(new_runtime, 'mock/other'))
  end

  describe 'with a registered extension provider' do
    before do
      @saved = ENV.fetch('ACME_API_KEY', nil)
      Riffer::Rig::Registrar.new('acme').provider(:acme) { Riffer::Providers::Mock }
    end

    after do
      ENV['ACME_API_KEY'] = @saved
      Riffer::Rig::Providers.unregister(:acme)
    end

    it 'switches to a registered provider whose setup field resolves' do
      ENV['ACME_API_KEY'] = 'sk-acme'
      Riffer::Rig::Registrar.new('acme').provider(
        :acme,
        setup: { fields: [{ name: :api_key, env: ['ACME_API_KEY'], secret: true, required: true }] }
      ) { Riffer::Providers::Mock }
      runtime = new_runtime

      command_events(runtime, 'acme/foo')

      assert_equal 'acme/foo', runtime.model
    end
  end
end
