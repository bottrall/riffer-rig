# frozen_string_literal: true

module Riffer::Rig::Runtime::ModelSetup
  extend self

  # @rbs model: String
  # @rbs known: Hash[Symbol, Hash[Symbol, String]]
  # @rbs host: Riffer::Rig::Hosts::_Host
  # @rbs env: Riffer::Rig::Env
  # @rbs auth_path: String
  # @rbs settings_path: String
  # @rbs sdk: singleton(Riffer::Rig::SDK)
  # @rbs return: (Hash[Symbol, Hash[Symbol, String]] | String)
  def credentials(model, known:, host:, env:, auth_path:, settings_path:, sdk:)
    rejection = Riffer::Rig::Settings::ModelOptions.rejection(model)
    return rejection if rejection

    provider = Riffer::Rig::Settings::ModelOptions.provider_for(model).to_s
    setup = Riffer::Rig::ProviderSetup.registered_setup(provider)
    return known unless setup

    gem = setup.sdk
    refusal = sdk.ensure(gem.name, gem.requirement, host: host) if gem
    return refusal if refusal

    empty = {} #: Hash[Symbol, String]
    held = known.fetch(provider.to_sym, empty)
    return known if setup.fields.select(&:required).all? { |field| held.key?(field.name) }

    values = Riffer::Rig::Credentials.install_values(
      provider, host:, env:, auth_path:, settings_path:, setup:, known: held
    )
    return "Not switching to #{model}: #{values}" if values.is_a?(String)

    known.merge(provider.to_sym => held.merge(values))
  end
end
