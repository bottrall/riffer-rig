# frozen_string_literal: true

class Riffer::Rig::Tools::McpSearch < Riffer::Tool
  LIMIT = 5 #: Integer

  identifier 'mcp_search'
  description 'Search the tools of the connected MCP servers and load the best matches, at most ' \
              "#{LIMIT}. MCP tools are not in your tool list until this loads them: " \
              'search with words for what you need done or the server it belongs to, then call the tools it loads.'

  params do
    required :query, :string, description: 'Words for what the tool does, or its server, such as "create issue"'
  end

  # @rbs context: Riffer::Agent::Context?
  # @rbs query: String
  # @rbs return: Riffer::Tools::Response
  def call(context:, query:)
    terms = query.downcase.scan(/[[:alnum:]]+/) #: Array[String]
    matches = ranked(context&.deferred_tools || [], terms).first(LIMIT)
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
