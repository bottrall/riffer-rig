# frozen_string_literal: true

module Riffer::Rig::Commands::Model
  extend self

  SAVE = '--save' #: String

  # @rbs env: Riffer::Rig::Env
  # @rbs auth_path: String
  # @rbs settings_path: String
  # @rbs sdk: singleton(Riffer::Rig::SDK)
  # @rbs return: Riffer::Rig::Command
  def command(env:, auth_path:, settings_path:, sdk: Riffer::Rig::SDK)
    Riffer::Rig::Command.new(
      'model',
      description: 'Switch the model for this session: /model provider/name, /model --save',
      extension: :core
    ) { |ctx| run(ctx, env:, auth_path:, settings_path:, sdk:) }
  end

  # @rbs ctx: Riffer::Rig::Command::Context
  # @rbs env: Riffer::Rig::Env
  # @rbs auth_path: String
  # @rbs settings_path: String
  # @rbs sdk: singleton(Riffer::Rig::SDK)
  # @rbs return: void
  def run(ctx, env:, auth_path:, settings_path:, sdk:)
    words = ctx.args.split
    save = words.delete(SAVE)
    model = words.join(' ')

    if model.empty?
      return ctx.say("Model: #{ctx.runtime.model}") unless save

      refusal = Riffer::Rig::Settings::File.store_model(ctx.runtime.model, path: settings_path)
      return ctx.host.notify(refusal, level: :error) if refusal

      return ctx.say("Saved #{ctx.runtime.model} to #{settings_path}")
    end

    provider = Riffer::Rig::Settings::ModelOptions.provider_for(model)
    return ctx.say(hint) unless provider && Riffer::Providers::Repository.find(provider)
    return unless ready?(ctx, model, provider, env:, auth_path:, settings_path:, sdk:)

    ctx.runtime.model = model
    refusal = Riffer::Rig::Settings::File.store_model(model, path: settings_path) if save
    ctx.host.notify(refusal, level: :error) if refusal
    saved = save && !refusal
    ctx.say(saved ? "Model switched to #{model} and saved to #{settings_path}" : "Model switched to #{model}")
  end

  private

  # @rbs return: String
  def hint
    "Use /model provider/name, with a provider from: #{Riffer::Rig::Providers.list}"
  end

  # The same setup flows the Loader runs when it builds a Runtime: the
  # provider's SDK gem, then its credentials, asked for when the host can ask.
  # @rbs ctx: Riffer::Rig::Command::Context
  # @rbs model: String
  # @rbs provider: String
  # @rbs env: Riffer::Rig::Env
  # @rbs auth_path: String
  # @rbs settings_path: String
  # @rbs sdk: singleton(Riffer::Rig::SDK)
  # @rbs return: bool
  def ready?(ctx, model, provider, env:, auth_path:, settings_path:, sdk:)
    setup = Riffer::Rig::ProviderSetup.registered_setup(provider)
    return true unless setup

    gem = setup.sdk
    if gem
      message = sdk.ensure(gem.name, gem.requirement, host: ctx.host)
      if message
        ctx.host.notify(message, level: :error)
        return false
      end
    end

    credentials_ready?(ctx, model, provider, setup, env:, auth_path:, settings_path:)
  end

  # @rbs ctx: Riffer::Rig::Command::Context
  # @rbs model: String
  # @rbs provider: String
  # @rbs setup: Riffer::Rig::ProviderSetup
  # @rbs env: Riffer::Rig::Env
  # @rbs auth_path: String
  # @rbs settings_path: String
  # @rbs return: bool
  def credentials_ready?(ctx, model, provider, setup, env:, auth_path:, settings_path:)
    missing = setup.fields.filter_map { |field| field.name if field.required }
                   .reject { |name| ctx.runtime.credentials.dig(provider.to_sym, name) }
    return true if missing.empty?

    empty = {} #: Hash[Symbol, String]
    stored = ctx.runtime.credentials.fetch(provider.to_sym, empty)
    values = Riffer::Rig::Credentials.install_values(
      provider, host: ctx.host, env:, auth_path:, settings_path:, setup:, known: stored
    )
    if values.is_a?(String)
      ctx.host.notify("Not switching to #{model}: #{values}", level: :error)
      return false
    end

    ctx.runtime.merge_credentials(provider.to_sym, stored.merge(values))
    true
  end
end
