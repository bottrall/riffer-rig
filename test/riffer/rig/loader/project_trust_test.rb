# frozen_string_literal: true

require 'test_helper'
require 'json'
require_relative '../../../support/confirming_host'
require_relative '../../../support/rig_files'

describe Riffer::Rig::Loader::ProjectTrust do
  include RigFiles

  before do
    @home = Dir.mktmpdir
    @file = File.join(@home, 'project.rb')
    File.write(@file, '')
  end

  after do
    FileUtils.remove_entry(@home)
  end

  def verdict(host = ConfirmingHost.new([true]), **)
    Riffer::Rig::Loader::ProjectTrust.verdict(@file, home: @home, host: host, **)
  end

  describe '.verdict' do
    it 'reports a malformed trust.json' do
      malform_trust

      assert_equal malformed_trust, verdict
    end

    it 'does not ask when trust.json is malformed' do
      malform_trust
      host = ConfirmingHost.new([true])
      verdict(host)

      assert_empty host.questions
    end

    it 'does not trust a file for a host that cannot confirm' do
      refute verdict(Riffer::Rig::Hosts::Null.new)
    end

    it 'stores nothing for a host that cannot confirm' do
      verdict(Riffer::Rig::Hosts::Null.new)

      refute_path_exists trust_file
    end

    it 'does not trust a file whose question was left unanswered' do
      refute verdict(ConfirmingHost.new([nil]))
    end

    it 'stores nothing for an unanswered question' do
      verdict(ConfirmingHost.new([nil]))

      refute_path_exists trust_file
    end

    it 'trusts a file with a stored yes' do
      verdict

      assert verdict(ConfirmingHost.new([false]))
    end

    it 'does not trust a file with a stored no' do
      verdict(ConfirmingHost.new([false]))

      refute verdict(ConfirmingHost.new([true]))
    end

    it 'does not ask again once an answer is stored' do
      verdict
      host = ConfirmingHost.new([true])
      verdict(host)

      assert_empty host.questions
    end

    it 'asks again about a file that changed' do
      verdict
      File.write(@file, 'changed')
      host = ConfirmingHost.new([true])
      verdict(host)

      assert_equal ["Trust #{@file}?"], host.questions
    end

    it 'asks the question it is given' do
      host = ConfirmingHost.new([true])
      verdict(host, question: 'Run it?')

      assert_equal ['Run it?'], host.questions
    end

    it "stores the answer by path with the file's SHA-256" do
      verdict

      assert_equal(
        { @file => { 'sha256' => Digest::SHA256.hexdigest(''), 'trusted' => true } },
        JSON.parse(File.read(trust_file))
      )
    end

    it 'reports a trust.json that turned malformed while the host confirmed' do
      host = ConfirmingHost.new
      malform = -> { malform_trust }
      host.define_singleton_method(:confirm) do |_question = nil|
        malform.call
        true
      end

      assert_equal malformed_trust, verdict(host)
    end

    it 'returns the answer' do
      assert verdict
    end
  end
end
