# frozen_string_literal: true

module Riffer::Rig::Mcp::Deferral
  extend self

  # @rbs rig: Riffer::Rig::Registrar
  # @rbs section: Symbol
  # @rbs deferring: Array[String]
  # @rbs return: void
  def register(rig, section, deferring)
    return if deferring.empty?

    search = Riffer::Rig::Tools::McpSearch
    rig.tool search
    rig.prompt(section) do
      "The tools of these MCP servers are not in your tool list: #{deferring.join(', ')}. " \
        "Load the ones a task needs with #{search.identifier} before calling them."
    end
  end
end
