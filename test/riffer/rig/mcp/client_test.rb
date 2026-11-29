# frozen_string_literal: true

require 'test_helper'
require_relative '../../../fixtures/mcp_https_server'

describe Riffer::Rig::Mcp::Client do
  before do
    @server = McpHttpsServer.new
    @ssl_cert_file = ENV.fetch('SSL_CERT_FILE', nil)
    ENV['SSL_CERT_FILE'] = @server.ca_file
  end

  after do
    ENV['SSL_CERT_FILE'] = @ssl_cert_file
    @server.stop
  end

  def tools(headers: {})
    Riffer::Rig::Mcp::Client.tools(name: 'web', url: @server.url, headers: headers)
  end

  it 'builds a tool class per server tool' do
    assert_equal %w[web__echo web__token], tools.map(&:name)
  end

  it 'sends the headers with each tool call' do
    token = tools(headers: { 'X-Token' => 'secret' }).find { |tool| tool.name == 'web__token' }

    assert_equal 'secret', token.new.call(context: nil).content
  end
end
