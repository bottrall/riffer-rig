# frozen_string_literal: true

module Riffer::Rig::Bundled
  Mcp = Riffer::Rig::Extension.new('mcp') do |rig|
    servers = rig.settings[:servers].to_h.transform_keys(&:to_s)
    servers.each do |name, server|
      rig.mcp(
        name,
        url: server[:url],
        headers: server[:headers].to_h.transform_keys(&:to_s),
        auth: Hash(server[:auth]),
        command: server[:command],
        args: server[:args].to_a,
        env: server[:env].to_h.transform_keys(&:to_s),
        defer: server.fetch(:defer, true)
      )
    end
    deferring = servers.select { |_name, server| server.fetch(:defer, true) }.keys
    Riffer::Rig::Mcp::Deferral.register(rig, :mcp, deferring)
  end #: Riffer::Rig::Extension
end
