# frozen_string_literal: true

module Riffer::Rig::Settings
  extend self

  # @rbs home: Hash[Symbol, untyped]
  # @rbs project: Hash[Symbol, untyped]
  # @rbs return: Hash[Symbol, untyped]
  def merge(home, project)
    merged = deep_merge(home, project)
    home_mcp = home[:mcp]
    project_mcp = project[:mcp]
    if home_mcp.is_a?(Hash) && project_mcp.is_a?(Hash)
      servers = home_mcp[:servers].to_h.merge(project_mcp[:servers].to_h)
      merged = merged.merge(mcp: home_mcp.merge(project_mcp, servers: servers))
    end
    documents = [home, project].map { |scope| Document.new(scope) }
    disabled = documents.flat_map(&:disabled).uniq
    catalog_files = documents.flat_map(&:catalog_files).uniq
    merged = merged.merge(catalog_files: catalog_files) if catalog_files.any?
    return merged if disabled.empty?

    extensions = merged[:extensions].is_a?(Hash) ? merged[:extensions] : {} #: Hash[Symbol, untyped]
    merged.merge(extensions: extensions.merge(disabled: disabled))
  end

  # @rbs settings: Hash[Symbol, untyped]
  # @rbs return: Hash[Symbol, untyped]
  def without_mcp_commands(settings)
    mcp = settings[:mcp]
    return settings unless mcp.is_a?(Hash) && mcp.key?(:servers)

    servers = mcp[:servers].is_a?(Hash) ? mcp[:servers] : {} #: Hash[Symbol, untyped]
    urls = servers.reject { |_name, server| server.is_a?(Hash) && server.key?(:command) }
    settings.merge(mcp: mcp.merge(servers: urls))
  end

  private

  # @rbs home: Hash[Symbol, untyped]
  # @rbs project: Hash[Symbol, untyped]
  # @rbs return: Hash[Symbol, untyped]
  def deep_merge(home, project)
    home.merge(project) do |_key, earlier, later|
      earlier.is_a?(Hash) && later.is_a?(Hash) ? deep_merge(earlier, later) : later
    end
  end
end
