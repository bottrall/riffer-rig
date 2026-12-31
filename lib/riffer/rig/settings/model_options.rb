# frozen_string_literal: true

module Riffer::Rig::Settings::ModelOptions
  extend self

  MODEL_STRING = %r{\A(?<provider>[^/\s]+)/\S+\z} #: Regexp

  NATIVE_TOOLS_BY_PROVIDER = {
    web_search: { anthropic: true, openai: true, azure: true, mock: true }.freeze
  }.freeze #: Hash[Symbol, Hash[Symbol, bool]]

  MAX_TOKENS_PARAMETERS = {
    anthropic: %i[max_tokens].freeze,
    openai: %i[max_output_tokens].freeze,
    azure: %i[max_output_tokens].freeze,
    gemini: %i[maxOutputTokens].freeze,
    openrouter: %i[max_tokens].freeze,
    alibaba: %i[max_tokens].freeze,
    deepseek: %i[max_output_tokens].freeze,
    hugging_face: %i[max_tokens].freeze,
    minimax: %i[max_tokens].freeze,
    mistral: %i[max_output_tokens].freeze,
    moonshot: %i[max_tokens].freeze,
    ollama: %i[max_tokens].freeze,
    vercel: %i[max_tokens].freeze,
    xai: %i[max_output_tokens].freeze,
    zai: %i[max_tokens].freeze,
    amazon_bedrock: %i[inference_config max_tokens].freeze,
    mock: %i[max_tokens].freeze
  }.freeze #: Hash[Symbol, Array[Symbol]]

  MAX_TOKENS_REQUIRED = %i[anthropic].freeze #: Array[Symbol]

  DEFAULT_MAX_TOKENS = 64_000

  # @rbs model: String
  # @rbs return: String?
  def provider_for(model)
    model[MODEL_STRING, :provider]
  end

  # @rbs model: String
  # @rbs return: String?
  def rejection(model)
    provider = provider_for(model)
    return if provider && Riffer::Providers::Repository.find(provider)

    "#{model} is not a provider/name model string; the provider is one of: #{Riffer::Rig::Providers.list}"
  end

  # @rbs level: String?
  # @rbs return: String?
  def reasoning_level(level)
    level if level && Riffer::Agent::Config::REASONING_LEVELS.include?(level.to_sym)
  end

  # @rbs level: String
  # @rbs return: String?
  def reasoning_rejection(level)
    return if reasoning_level(level)

    "#{level} is not a reasoning level; riffer accepts: #{Riffer::Agent::Config::REASONING_LEVELS.join(' ')}"
  end

  # @rbs model: String
  # @rbs return: Hash[Symbol, untyped]
  def model_options(model)
    return { cache_control: { type: :ephemeral } } if provider_for(model) == 'anthropic'

    {}
  end

  # @rbs model: String
  # @rbs max_tokens: Integer?
  # @rbs return: Hash[Symbol, untyped]
  def max_tokens_options(model, max_tokens)
    provider = provider_for(model)&.to_sym
    path = provider && MAX_TOKENS_PARAMETERS[provider]
    limit = max_tokens || (DEFAULT_MAX_TOKENS if MAX_TOKENS_REQUIRED.include?(provider))
    return {} unless path && limit

    innermost = { path.fetch(-1) => limit } #: Hash[Symbol, untyped]
    path.reverse.drop(1).reduce(innermost) { |nested, parent| { parent => nested } }
  end

  # @rbs model: String
  # @rbs return: Array[Symbol]
  def native_tools(model)
    provider = provider_for(model)&.to_sym
    NATIVE_TOOLS_BY_PROVIDER.filter_map { |tool, providers| tool if provider && providers.key?(provider) }
  end

  # @rbs options: Hash[Symbol, untyped]
  # @rbs return: Hash[Symbol, untyped]
  def enabled_native_tools(options)
    options.slice(*NATIVE_TOOLS_BY_PROVIDER.keys).select { |_tool, switch| switch }
  end

  # @rbs model: String
  # @rbs switches: Hash[Symbol, untyped]
  # @rbs return: Hash[Symbol, untyped]
  def native_options(model, switches)
    switches.slice(*native_tools(model))
  end
end
