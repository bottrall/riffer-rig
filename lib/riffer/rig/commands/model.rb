# frozen_string_literal: true

module Riffer::Rig::Commands::Model
  extend self

  SAVE = '--save' #: String

  # @rbs settings_path: String
  # @rbs sdk: singleton(Riffer::Rig::SDK)
  # @rbs return: Riffer::Rig::Command
  def command(settings_path:, sdk: Riffer::Rig::SDK)
    Riffer::Rig::Command.new(
      'model',
      description: 'Switch the model for this session: /model provider/name, /model --save',
      extension: :core
    ) { |ctx| run(ctx, settings_path:, sdk:) }
  end

  # @rbs ctx: Riffer::Rig::Command::Context
  # @rbs settings_path: String
  # @rbs sdk: singleton(Riffer::Rig::SDK)
  # @rbs return: void
  def run(ctx, settings_path:, sdk:)
    words = ctx.args.split
    save = words.delete(SAVE)
    model = words.join(' ')

    if model.empty?
      return ctx.say("Model: #{ctx.runtime.model}") unless save

      refusal = Riffer::Rig::Settings::File.store_model(ctx.runtime.model, path: settings_path)
      return ctx.host.notify(refusal, level: :error) if refusal

      return ctx.say("Saved #{ctx.runtime.model} to #{settings_path}")
    end

    return ctx.say(hint) if Riffer::Rig::Settings::ModelOptions.rejection(model)

    unready = ctx.runtime.prepare_model(model, sdk:)
    return ctx.host.notify(unready, level: :error) if unready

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
end
