# frozen_string_literal: true

require 'test_helper'
require 'acp/sdk'
require_relative '../../../support/answering_host'

describe Riffer::Rig::ACP::ConfigOptions do
  def runtime(**)
    @runtime ||= Riffer::Rig::Runtime.new('mock/test', env: Riffer::Rig::Env.new({}), **)
  end

  def options(**)
    @options ||= Riffer::Rig::ACP::ConfigOptions.new(runtime(**))
  end

  def option(id)
    options.announce.find { |option| option.id == id }
  end

  def values(id)
    option(id).kind.options.map(&:value)
  end

  def current(id)
    option(id).kind.current_value
  end

  def levels
    Riffer::Agent::Config::REASONING_LEVELS.map(&:to_s)
  end

  describe '#announce' do
    it 'lists the model, then the reasoning level, under the categories clients look for' do
      assert_equal(
        [%w[model model], %w[reasoning thought_level]],
        options.announce.map { |option| [option.id, option.category] }
      )
    end

    it 'offers the current model when the settings list none' do
      assert_equal %w[mock/test], values('model')
    end

    it 'offers the settings models and the current one' do
      options(settings: { models: %w[mock/one mock/two] })

      assert_equal %w[mock/one mock/two mock/test], values('model')
    end

    it 'keeps offering the model the session started with after a switch' do
      options
      runtime.model = 'mock/other'

      assert_equal %w[mock/test mock/other], values('model')
    end

    it 'reports the current model' do
      options
      runtime.model = 'mock/other'

      assert_equal 'mock/other', current('model')
    end

    it 'offers the default level only while no level is set' do
      assert_equal ['default', *levels], values('reasoning')
    end

    it 'offers the levels alone once one is set' do
      options(reasoning: 'high')

      assert_equal levels, values('reasoning')
    end

    it 'reports the current reasoning level' do
      options(reasoning: 'high')

      assert_equal 'high', current('reasoning')
    end
  end

  describe '#changed?' do
    it 'is false while the announced options still hold' do
      options.announce

      refute_predicate options, :changed?
    end

    it 'is true once a value differs from the announced one' do
      options.announce
      runtime.reasoning = 'high'

      assert_predicate options, :changed?
    end
  end

  describe '#change' do
    it 'refuses an unknown option' do
      assert_equal 'Unknown config option: mode', options.change('mode', 'code')
    end

    it 'refuses a model that cannot be used' do
      assert_equal Riffer::Rig::Settings::ModelOptions.rejection('sonnet'), options.change('model', 'sonnet')
    end

    it 'never asks the client for credentials, because it is waiting for this answer' do
      host = AnsweringHost.new('sk-new')
      Dir.mktmpdir do |home|
        options(host: host, auth_path: File.join(home, 'auth.json'), settings_path: File.join(home, 'settings.json'))
        options.change('model', 'gemini/gem-2.5-pro')
      end

      assert_empty host.asked
    end

    it 'refuses a level it does not offer' do
      assert_equal "turbo is not one of: default, #{levels.join(', ')}", options.change('reasoning', 'turbo')
    end

    it 'switches the model of an idle Runtime' do
      options.change('model', 'mock/other')

      assert_equal 'mock/other', runtime.model
    end

    it 'switches the reasoning level of an idle Runtime' do
      options.change('reasoning', 'high')

      assert_equal 'high', runtime.reasoning
    end

    it 'leaves the Runtime alone when the value is already current' do
      switches = []
      runtime.on_model_change { |model| switches << model }
      runtime.on_reasoning_change { |level| switches << level }
      options.change('model', 'mock/test')
      options.change('reasoning', 'default')

      assert_empty switches
    end

    it 'queues a change while a turn another connection started is running' do
      options
      during = nil
      runtime.agent.provider.stub_response('Hi.')
      runtime.prompt('hello') do
        options.change('model', 'mock/other')
        during ||= runtime.model
      end

      assert_equal 'mock/test', during
    end
  end

  describe '#during_turn' do
    it 'applies a change left queued by a turn another connection started' do
      options
      runtime.agent.provider.stub_response('Hi.')
      runtime.prompt('hello') { options.change('model', 'mock/other') }
      model = nil
      options.during_turn { model = runtime.model }

      assert_equal 'mock/other', model
    end

    it 'keeps the model of the Runtime until the turn ends' do
      during = nil
      options.during_turn do
        options.change('model', 'mock/other')
        during = runtime.model
      end

      assert_equal 'mock/test', during
    end

    it 'reports a queued value as the current one' do
      during = nil
      options.during_turn do
        options.change('reasoning', 'high')
        during = current('reasoning')
      end

      assert_equal 'high', during
    end

    it 'applies the queued changes once the turn ends' do
      options.during_turn do
        options.change('model', 'mock/other')
        options.change('reasoning', 'high')
      end

      assert_equal %w[mock/other high], [runtime.model, runtime.reasoning]
    end

    it 'drops a queued change when the value the Runtime already has is picked again' do
      options.during_turn do
        options.change('reasoning', 'high')
        options.change('reasoning', 'default')
      end

      assert_nil runtime.reasoning
    end

    it 'keeps a level the turn itself set after the earlier one was picked again' do
      options.during_turn do
        options.change('reasoning', 'default')
        runtime.reasoning = 'low'
      end

      assert_equal 'low', runtime.reasoning
    end

    it 'applies the queued changes when the turn raises' do
      begin
        options.during_turn do
          options.change('model', 'mock/other')
          raise 'status=401'
        end
      rescue RuntimeError
        nil
      end

      assert_equal 'mock/other', runtime.model
    end

    it 'waits for the running turn when an overlapping one ends first' do
      during = nil
      options.during_turn do
        options.change('model', 'mock/other')
        options.during_turn { nil }
        during = runtime.model
      end

      assert_equal 'mock/test', during
    end
  end
end
