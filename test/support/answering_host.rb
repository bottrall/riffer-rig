# frozen_string_literal: true

require 'forwardable'

class AnsweringHost
  extend Forwardable

  def_delegators :@null, :confirm, :notify, :progress

  attr_reader :asked

  def initialize(answer, &while_asked)
    @null = Riffer::Rig::Hosts::Null.new
    @answer = answer
    @while_asked = while_asked
    @asked = []
  end

  def capabilities
    Set[:ask]
  end

  def ask(question = nil, options: nil, secret: false)
    @asked << { question: question, secret: secret }
    @while_asked&.call
    @answer
  end
end
