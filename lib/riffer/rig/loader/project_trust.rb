# frozen_string_literal: true

require 'digest'

module Riffer::Rig::Loader::ProjectTrust
  extend self

  # @rbs path: String
  # @rbs home: String
  # @rbs host: Riffer::Rig::Hosts::_Host
  # @rbs question: String
  # @rbs return: (bool | String)
  def verdict(path, home:, host:, question: "Trust #{path}?")
    trust_path = Riffer::Rig::Directories.riffer(home, 'trust.json')
    decisions = Riffer::Rig::Trust.read(trust_path)
    return decisions if decisions.is_a?(String)

    sha256 = Digest::SHA256.file(path).hexdigest
    stored = decisions[path]
    return stored.trusted if stored && stored.sha256 == sha256

    answer = host.confirm(question) if host.capabilities.include?(:confirm)
    return false if answer.nil?

    decision = Riffer::Rig::Trust::Decision.new(sha256: sha256, trusted: answer)
    Riffer::Rig::Trust.store(trust_path, path, decision) || answer
  end
end
