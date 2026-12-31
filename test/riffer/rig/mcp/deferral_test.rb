# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Mcp::Deferral do
  def registered(*deferring)
    Riffer::Rig::Registrar.new('mcp').tap { |rig| Riffer::Rig::Mcp::Deferral.register(rig, :mcp, deferring) }
  end

  describe '.register' do
    it 'registers nothing when no server defers its tools' do
      assert_empty registered.registrations
    end

    it 'registers the search tool' do
      assert_equal({ 'mcp_search' => Riffer::Rig::Tools::McpSearch }, registered('docs').tools)
    end

    it 'names the servers that defer their tools in the prompt section' do
      assert_equal(
        'The tools of these MCP servers are not in your tool list: docs, web. ' \
        'Load the ones a task needs with mcp_search before calling them.',
        registered('docs', 'web').prompts.fetch(:mcp).call(nil)
      )
    end
  end
end
