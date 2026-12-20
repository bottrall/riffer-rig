# frozen_string_literal: true

module Riffer::Rig::Bundled
  Mcp = Riffer::Rig::Extension.new('mcp') do |rig|
    servers = rig.settings[:servers].to_h
    defers = servers.transform_values { |server| server.fetch(:defer, true) }
    servers.each do |name, server|
      rig.mcp(
        name.to_s,
        url: server.fetch(:url),
        headers: server[:headers].to_h.transform_keys(&:to_s),
        auth: Hash(server[:auth]),
        defer: defers.fetch(name)
      )
    end
    deferring = defers.select { |_name, defer| defer }.keys
    unless deferring.empty?
      search = Riffer::Rig::Tools::McpSearch
      rig.tool search
      rig.prompt(:mcp) do
        "The tools of these MCP servers are not in your tool list: #{deferring.join(', ')}. " \
          "Load the ones a task needs with #{search.identifier} before calling them."
      end
    end
  end #: Riffer::Rig::Extension
end
