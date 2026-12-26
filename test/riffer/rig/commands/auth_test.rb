# frozen_string_literal: true

require 'test_helper'
require 'forwardable'
require 'fileutils'

class AnsweringAuthHost
  extend Forwardable

  def_delegators :@null, :confirm, :notify, :progress

  def initialize(answer)
    @null = Riffer::Rig::Hosts::Null.new
    @answer = answer
  end

  def capabilities
    Set[:ask]
  end

  def ask(_question = nil, options: nil, secret: false)
    @answer
  end
end

describe Riffer::Rig::Commands::Auth do
  def secret_env_vars
    %w[
      ANTHROPIC_API_KEY OPENAI_API_KEY GEMINI_API_KEY OPENROUTER_API_KEY
      AZURE_OPENAI_API_KEY AWS_BEARER_TOKEN_BEDROCK
    ]
  end

  before do
    @saved_env = secret_env_vars.to_h { |name| [name, ENV.fetch(name, nil)] }
    secret_env_vars.each { |name| ENV[name] = nil }
    @home = Dir.mktmpdir
    @paths = { auth_path: File.join(@home, 'auth.json'), settings_path: File.join(@home, 'settings.json') }
  end

  after do
    @saved_env.each { |name, value| ENV[name] = value }
    FileUtils.remove_entry(@home)
  end

  def new_runtime(**)
    Riffer::Rig::Runtime.new('mock/test', **@paths, **)
  end

  def command_events(runtime, args)
    events = []
    runtime.run_command('auth', args) { |event| events << event }
    events
  end

  def output(text)
    Riffer::Rig::Events::CommandOutput.new('auth', text)
  end

  def malform_auth
    FileUtils.mkdir_p(File.dirname(@paths[:auth_path]))
    File.write(@paths[:auth_path], '{"openai":{"a":1},}')
  end

  def malformed_auth
    Riffer::Rig::Events::Notify.new("#{@paths[:auth_path]} is not valid JSON at line 1 column 19", :error)
  end

  describe 'listing' do
    it 'reports a malformed auth.json once instead of the statuses' do
      malform_auth

      assert_equal [malformed_auth], command_events(new_runtime, '')
    end

    it 'reports each provider with its status' do
      ENV['ANTHROPIC_API_KEY'] = 'sk-env'
      Riffer::Rig::Credentials.store(:openai, { api_key: 'sk-stored' }, **@paths)

      assert_equal(
        [output(<<~TABLE.chomp)],
          alibaba           missing
          amazon_bedrock    chain
          anthropic         env
          anthropic_vertex  missing
          azure             missing
          deepseek          missing
          gemini            missing
          google_cloud      missing
          hugging_face      missing
          minimax           missing
          mistral           missing
          moonshot          missing
          ollama            missing
          openai            stored
          openrouter        missing
          vercel            missing
          xai               missing
          zai               missing
        TABLE
        command_events(new_runtime, '')
      )
    end
  end

  describe 're-running a provider' do
    before do
      @api_key = Riffer.config.anthropic.api_key
    end

    after do
      Riffer.config.anthropic.api_key = @api_key
    end

    it 'rejects an unknown provider with the providers in the hint' do
      runtime = new_runtime

      assert_equal(
        [output(
          'Use /auth <provider> or /auth remove <provider>, with a provider from: ' \
          'alibaba, amazon_bedrock, anthropic, anthropic_vertex, azure, deepseek, gemini, google_cloud, ' \
          'hugging_face, minimax, mistral, moonshot, ollama, openai, openrouter, vercel, xai, zai'
        )],
        command_events(runtime, 'acme')
      )
    end

    it 'reports a malformed auth.json' do
      malform_auth

      assert_equal [malformed_auth], command_events(new_runtime, 'anthropic')
    end

    it 'refuses through notify when the host declines' do
      runtime = new_runtime

      assert_equal(
        [Riffer::Rig::Events::Notify.new(
          'anthropic has no api_key (ANTHROPIC_API_KEY); set it in the environment or run riffer interactively ' \
          'to paste it (create one at https://console.anthropic.com/settings/keys)',
          :error
        )],
        command_events(runtime, 'anthropic')
      )
    end

    it 'does not merge credentials into the Runtime when the host declines' do
      runtime = new_runtime
      command_events(runtime, 'anthropic')

      assert_empty runtime.credentials
    end

    it 'updates the Runtime credentials' do
      runtime = new_runtime(host: AnsweringAuthHost.new('sk-new'))
      command_events(runtime, 'anthropic')

      assert_equal({ api_key: 'sk-new' }, runtime.credentials[:anthropic])
    end

    it 'reports the update' do
      runtime = new_runtime(host: AnsweringAuthHost.new('sk-new'))

      assert_equal [output('Updated anthropic credentials')], command_events(runtime, 'anthropic')
    end
  end

  describe 'removing a provider' do
    it 'rejects an unknown provider with the providers in the hint' do
      runtime = new_runtime

      assert_equal(
        [output(
          'Use /auth <provider> or /auth remove <provider>, with a provider from: ' \
          'alibaba, amazon_bedrock, anthropic, anthropic_vertex, azure, deepseek, gemini, google_cloud, ' \
          'hugging_face, minimax, mistral, moonshot, ollama, openai, openrouter, vercel, xai, zai'
        )],
        command_events(runtime, 'remove acme')
      )
    end

    it 'reports a malformed auth.json instead of the removal' do
      malform_auth

      assert_equal [malformed_auth], command_events(new_runtime, 'remove openai')
    end

    it 'removes the stored credentials' do
      Riffer::Rig::Credentials.store(:openai, { api_key: 'sk-openai' }, **@paths)
      command_events(new_runtime, 'remove openai')

      assert_equal :missing, Riffer::Rig::Credentials.status(:openai, auth_path: @paths[:auth_path])
    end

    it 'reports the removal' do
      runtime = new_runtime

      assert_equal [output('Removed stored openai credentials')], command_events(runtime, 'remove openai')
    end
  end

  describe 'malformed arguments' do
    it 'prints the usage' do
      assert_equal [output('Use /auth, /auth <provider> or /auth remove <provider>')],
                   command_events(new_runtime, 'anthropic extra')
    end

    it 'prints the hint for a bare remove' do
      assert_equal(
        [output(
          'Use /auth <provider> or /auth remove <provider>, with a provider from: ' \
          'alibaba, amazon_bedrock, anthropic, anthropic_vertex, azure, deepseek, gemini, google_cloud, ' \
          'hugging_face, minimax, mistral, moonshot, ollama, openai, openrouter, vercel, xai, zai'
        )],
        command_events(new_runtime, 'remove')
      )
    end
  end

  describe 'with a registered extension provider' do
    before do
      @saved = ENV.fetch('ACME_API_KEY', nil)
      ENV['ACME_API_KEY'] = nil
      Riffer::Rig::Registrar.new('acme').provider(:acme) { Riffer::Providers::Mock }
    end

    after do
      ENV['ACME_API_KEY'] = @saved
      Riffer::Rig::Providers.unregister(:acme)
    end

    it 'lists the registered provider with its status' do
      text = command_events(new_runtime, '').first.text

      assert_match(/^acme\s+missing$/, text)
    end

    it 'names the registered provider in the hint' do
      text = command_events(new_runtime, 'remove bogus').first.text

      assert_match(/with a provider from: .*acme/, text)
    end
  end
end
