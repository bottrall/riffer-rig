# frozen_string_literal: true

class Riffer::Rig::ProviderSetup
  Sdk = Data.define(
    :name, #: String
    :requirement #: String
  )

  # @dynamic url, sdk, fields
  attr_reader :url #: String?
  attr_reader :sdk #: Riffer::Rig::ProviderSetup::Sdk?
  attr_reader :fields #: Array[Riffer::Rig::ProviderSetup::Field]

  # @rbs @chain: bool | ^() -> bool

  # @rbs fields: Array[Riffer::Rig::ProviderSetup::Field]
  # @rbs url: String?
  # @rbs chain: bool | ^() -> bool
  # @rbs sdk: [String, String]?
  # @rbs return: void
  def initialize(fields:, url: nil, chain: false, sdk: nil)
    @url = url
    @chain = chain
    @sdk = sdk && Sdk.new(name: sdk[0], requirement: sdk[1])
    @fields = fields.dup.freeze
    freeze
  end

  # @rbs return: bool
  def chain?
    chain = @chain
    chain.is_a?(Proc) ? chain.call : chain
  end

  AWS_SHARED_CONFIG_REGION = lambda do
    require 'aws-sdk-core'
    Object.const_get(:Aws).shared_config.region
  rescue LoadError
    nil
  end #: ^() -> String?

  TABLE = {
    anthropic: new(
      url: 'https://console.anthropic.com/settings/keys',
      fields: [Field.new(name: :api_key, env: ['ANTHROPIC_API_KEY'], secret: true, required: true)]
    ),
    openai: new(
      url: 'https://platform.openai.com/api-keys',
      fields: [
        Field.new(name: :api_key, env: ['OPENAI_API_KEY'], secret: true, required: true),
        Field.new(name: :base_url, env: ['OPENAI_BASE_URL'], secret: false, required: false)
      ]
    ),
    gemini: new(
      url: 'https://aistudio.google.com/app/apikey',
      fields: [Field.new(name: :api_key, env: ['GEMINI_API_KEY'], secret: true, required: true)]
    ),
    openrouter: new(
      url: 'https://openrouter.ai/keys',
      fields: [Field.new(name: :api_key, env: ['OPENROUTER_API_KEY'], secret: true, required: true)]
    ),
    azure: new(
      url: 'https://portal.azure.com',
      fields: [
        Field.new(name: :endpoint, env: ['AZURE_OPENAI_ENDPOINT'], secret: false, required: true),
        Field.new(name: :api_key, env: ['AZURE_OPENAI_API_KEY'], secret: true, required: true)
      ]
    ),
    alibaba: new(fields: [Field.new(name: :api_key, env: ['DASHSCOPE_API_KEY'], secret: true, required: true)]),
    deepseek: new(fields: [Field.new(name: :api_key, env: ['DEEPSEEK_API_KEY'], secret: true, required: true)]),
    hugging_face: new(fields: [Field.new(name: :api_key, env: ['HF_TOKEN'], secret: true, required: true)]),
    minimax: new(fields: [Field.new(name: :api_key, env: ['MINIMAX_API_KEY'], secret: true, required: true)]),
    mistral: new(fields: [Field.new(name: :api_key, env: ['MISTRAL_API_KEY'], secret: true, required: true)]),
    moonshot: new(fields: [Field.new(name: :api_key, env: ['MOONSHOT_API_KEY'], secret: true, required: true)]),
    ollama: new(fields: [Field.new(name: :api_key, env: ['OLLAMA_API_KEY'], secret: true, required: true)]),
    vercel: new(fields: [Field.new(name: :api_key, env: ['AI_GATEWAY_API_KEY'], secret: true, required: true)]),
    xai: new(fields: [Field.new(name: :api_key, env: ['XAI_API_KEY'], secret: true, required: true)]),
    zai: new(fields: [Field.new(name: :api_key, env: ['ZAI_API_KEY'], secret: true, required: true)]),
    amazon_bedrock: new(
      url: 'https://console.aws.amazon.com/bedrock',
      chain: true,
      sdk: ['aws-sdk-bedrockruntime', '~> 1.0'],
      fields: [
        Field.new(
          name: :region,
          env: %w[AWS_REGION AWS_DEFAULT_REGION],
          secret: false,
          required: true,
          fallback: AWS_SHARED_CONFIG_REGION
        ),
        Field.new(name: :api_token, env: ['AWS_BEARER_TOKEN_BEDROCK'], secret: true, required: false)
      ]
    )
  }.freeze #: Hash[Symbol, Riffer::Rig::ProviderSetup]

  # @rbs missing: Array[Symbol]
  # @rbs return: String
  def missing_fields(missing)
    fields.filter_map { |field| "#{field.name} (#{field.env.join(' or ')})" if missing.include?(field.name) }
          .join(', ')
  end

  # @rbs hash: Hash[Symbol, untyped]
  # @rbs return: Riffer::Rig::ProviderSetup
  def self.from(hash)
    fields = hash.fetch(:fields).map do |field|
      Field.new(
        name: field.fetch(:name),
        env: field.fetch(:env),
        secret: field.fetch(:secret, false),
        required: field.fetch(:required, false),
        fallback: field[:fallback]
      )
    end
    new(fields: fields, url: hash[:url], chain: hash.fetch(:chain, false), sdk: hash[:sdk])
  end

  # @rbs identifier: String | Symbol
  # @rbs return: Riffer::Rig::ProviderSetup?
  def self.registered_setup(identifier)
    Riffer::Rig::Providers.setup(identifier) || TABLE[identifier.to_sym]
  end

  # @rbs identifier: String | Symbol
  # @rbs return: Riffer::Rig::ProviderSetup
  def self.for(identifier)
    registered_setup(identifier) ||
      new(fields: [Field.new(name: :api_key, env: ["#{identifier.to_s.upcase}_API_KEY"], secret: true, required: true)])
  end
end
