# frozen_string_literal: true

class Riffer::Rig::Tools::McpSearch < Riffer::Tool
  DEFAULT_LIMIT = 5 #: Integer

  identifier 'mcp_search'
  description 'Search the tools of the connected MCP servers and load the best matches. MCP tools are not in your ' \
              'tool list until this loads them: search with words for what you need done or the server it ' \
              'belongs to, then call the tools it loads. Results are capped at limit, best first, so if the ' \
              'tool you need is not among them, search more narrowly or raise limit. A tool named exactly in the ' \
              'query always loads.'

  params do
    required :query,
             :string,
             description: 'Words for what the tool does or its server, such as "create issue", or exact tool names'
    optional :limit, :integer, description: 'Most tools to load', default: DEFAULT_LIMIT
  end

  # @rbs context: Riffer::Agent::Context?
  # @rbs query: String
  # @rbs limit: Integer
  # @rbs return: Riffer::Tools::Response
  def call(context:, query:, limit: DEFAULT_LIMIT)
    return error('limit must be >= 1', type: :invalid_argument) if limit < 1

    deferred = context&.deferred_tools || []
    words = query.split(/[\s,]+/)
    named = deferred.select { |tool| words.include?(tool.name) }
    terms = query.downcase.scan(/[[:alnum:]]+/) #: Array[String]
    matches = named + ranked(deferred - named, terms).first([limit - named.size, 0].max)
    matches.empty? ? text("No MCP tool matches \"#{query}\". Try other words.") : load_tools(matches)
  end

  private

  # @rbs tools: Array[singleton(Riffer::Tool)]
  # @rbs terms: Array[String]
  # @rbs return: Array[singleton(Riffer::Tool)]
  def ranked(tools, terms)
    tools.group_by { |tool| score(tool, terms) }
         .reject { |points, _group| points.zero? }
         .sort_by { |points, _group| -points }
         .flat_map { |_points, group| group }
  end

  # @rbs tool: singleton(Riffer::Tool)
  # @rbs terms: Array[String]
  # @rbs return: Integer
  def score(tool, terms)
    name = tool.name.downcase
    description = tool.description.to_s.downcase
    terms.sum do |term|
      if name.include?(term) then 2
      elsif description.include?(term) then 1
      else 0
      end
    end
  end
end
