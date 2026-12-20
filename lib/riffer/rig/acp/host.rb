# frozen_string_literal: true

require 'acp/sdk'
require 'securerandom'

class Riffer::Rig::ACP::Host
  include Riffer::Rig::Hosts::NonInteractive

  CAPABILITIES = Set[:notify, :ask, :confirm].freeze #: Set[Symbol]
  BUILDING_CAPABILITIES = Set[:notify].freeze #: Set[Symbol]

  # @rbs @client: ::ACP::AgentConnection::Client
  # @rbs @session_id: String?
  # @rbs @buffered: Array[::ACP::Types::SessionUpdate::t]
  # @rbs @lock: Thread::Mutex

  # @dynamic client=
  attr_writer :client #: ::ACP::AgentConnection::Client

  # @rbs client: ::ACP::AgentConnection::Client
  # @rbs return: void
  def initialize(client:)
    @client = client
    @session_id = nil
    @buffered = []
    @lock = Mutex.new
  end

  # @rbs return: Set[Symbol]
  def capabilities
    @session_id ? CAPABILITIES : BUILDING_CAPABILITIES
  end

  # @rbs question: String?
  # @rbs options: Array[String]?
  # @rbs secret: bool
  # @rbs return: String?
  def ask(question = nil, options: nil, secret: false)
    id = @session_id
    return super unless id && !secret
    return elicit(id, question.to_s) unless options

    selected = permit(id, question.to_s, Riffer::Rig::ACP::Mapper.choices(options))
    selected if options.include?(selected)
  end

  # @rbs question: String?
  # @rbs return: bool
  def confirm?(question = nil)
    id = @session_id
    return super unless id

    permit(id, question.to_s, Riffer::Rig::ACP::Mapper::CONFIRM_OPTIONS) == Riffer::Rig::ACP::Mapper::CONFIRMED
  end

  # @rbs message: String?
  # @rbs level: Symbol
  # @rbs return: void
  def notify(message = nil, level: :info)
    update(Riffer::Rig::ACP::Mapper.notice(message.to_s))
  end

  # @rbs update: ::ACP::Types::SessionUpdate::t
  # @rbs return: void
  def update(update)
    @lock.synchronize do
      id = @session_id
      id ? @client.update(id, update) : @buffered << update
    end
  end

  # @rbs label: String?
  # @rbs &block: ? () -> void
  # @rbs return: void
  def progress(label = nil, &block)
    notify(label) if label
    block&.call
  end

  # @rbs id: String
  # @rbs return: void
  def session_id=(id)
    @lock.synchronize do
      @session_id = id
      @buffered.each { |update| @client.update(id, update) }
      @buffered = []
    end
  end

  private

  # @rbs id: String
  # @rbs question: String
  # @rbs options: Array[::ACP::Types::PermissionOption]
  # @rbs return: String?
  def permit(id, question, options)
    asked_client = @client
    question_call_id = SecureRandom.uuid
    asked_client.update(id, Riffer::Rig::ACP::Mapper.permission_call(question_call_id, question))
    request = Riffer::Rig::ACP::Mapper.permission_request(id, question_call_id, question, options)
    selected = Riffer::Rig::ACP::Mapper.selected_option(asked_client.request_permission(request))
    asked_client.update(id, Riffer::Rig::ACP::Mapper.permission_done(question_call_id, selected))
    selected
  end

  # @rbs id: String
  # @rbs question: String
  # @rbs return: String?
  def elicit(id, question)
    request = Riffer::Rig::ACP::Mapper.elicitation_request(id, question)
    Riffer::Rig::ACP::Mapper.elicited_answer(@client.create_elicitation(request))
  end
end
