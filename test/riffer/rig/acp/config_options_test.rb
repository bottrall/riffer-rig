# frozen_string_literal: true

require 'test_helper'
require 'acp/sdk'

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

  describe '#announce' do
    it 'lists the model, the reasoning level and the native tools, under the categories clients look for' do
      assert_equal(
        [%w[model model], %w[reasoning thought_level], %w[web_search model_config]],
        options.announce.map { |option| [option.id, option.category] }
      )
    end

    it 'leaves out the native tools the model does not support' do
      options
      runtime.model = 'gemini/gem-2.5-pro'

      assert_equal %w[model reasoning], options.announce.map(&:id)
    end

    it 'offers the values of the option' do
      assert_equal %w[off on], values('web_search')
    end

    it 'reports the active value as the current one' do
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

    it 'returns why the option refuses the value' do
      assert_equal Riffer::Rig::Settings::ModelOptions.rejection('sonnet'), options.change('model', 'sonnet')
    end

    it 'switches the model of an idle Runtime' do
      options.change('model', 'mock/other')

      assert_equal 'mock/other', runtime.model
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

    it 'offers a queued model the session does not list' do
      offered = nil
      options.during_turn do
        options.change('model', 'mock/other')
        offered = values('model')
      end

      assert_equal %w[mock/test mock/other], offered
    end

    it 'offers the native tools of the queued model' do
      options(credentials: { gemini: { api_key: 'held' } })
      offered = nil
      options.during_turn do
        options.change('model', 'gemini/gem-2.5-pro')
        offered = options.announce.map(&:id)
      end

      assert_equal %w[model reasoning], offered
    end

    it 'applies a queued native tool change even when the model queued after it does not support the tool' do
      options(credentials: { gemini: { api_key: 'held' } }, native_tools: { web_search: true })
      options.during_turn do
        options.change('web_search', 'off')
        options.change('model', 'gemini/gem-2.5-pro')
      end
      runtime.model = 'mock/test'

      assert_equal 'off', current('web_search')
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
