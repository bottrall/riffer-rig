# frozen_string_literal: true

class Riffer::Rig::Mcp::Declaration
  include Riffer::Rig::Support::Equatable

  # @dynamic url, headers, auth, command, args, env, defer
  attr_reader :url #: String?
  attr_reader :headers #: Hash[String, String]
  attr_reader :auth #: Hash[Symbol, Array[String]]
  attr_reader :command #: String?
  attr_reader :args #: Array[String]
  attr_reader :env #: Hash[String, String]
  attr_reader :defer #: bool

  # @rbs url: String?
  # @rbs headers: Hash[String, String]
  # @rbs auth: Hash[Symbol, Array[String]]
  # @rbs command: String?
  # @rbs args: Array[String]
  # @rbs env: Hash[String, String]
  # @rbs defer: bool
  # @rbs return: void
  def initialize(url: nil, headers: {}, auth: {}, command: nil, args: [], env: {}, defer: false)
    raise ArgumentError, 'a declaration takes a url or a command, not both' if url && command
    raise ArgumentError, 'a declaration takes a url or a command' unless url || command

    @url = url
    @headers = headers
    @auth = auth
    @command = command
    @args = args
    @env = env
    @defer = defer
    freeze
  end

  # @rbs return: Hash[String, String]
  def templates
    command ? env : headers
  end

  # @rbs values: Hash[String, String]
  # @rbs return: Riffer::Rig::Mcp::Declaration
  def with_templates(values)
    self.class.new(**to_h, **(command ? { env: values } : { headers: values }))
  end

  # @rbs return: Hash[Symbol, untyped]
  def to_h
    { url: url, headers: headers, auth: auth, command: command, args: args, env: env, defer: defer }
  end
end
