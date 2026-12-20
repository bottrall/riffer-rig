# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Tools::McpSearch do
  def tool(name, description)
    Class.new(Riffer::Tool) do
      identifier name
      description description
    end
  end

  def search(query, deferred)
    context = Riffer::Agent::Context.new({})
    context.deferred_tools = deferred
    Riffer::Rig::Tools::McpSearch.new.call(context: context, query: query)
  end

  let(:create_issue) { tool('tracker__create_issue', 'Opens a new issue.') }
  let(:list_issues) { tool('tracker__list_issues', 'Lists the open issues.') }
  let(:search_docs) { tool('docs__search', 'Finds pages in the docs.') }

  it 'finds no tool without a context' do
    assert_empty Riffer::Rig::Tools::McpSearch.new.call(context: nil, query: 'issue').loaded_tools
  end

  it 'tells the model when no tool matches' do
    assert_equal 'No MCP tool matches "deploy". Try other words.', search('deploy', [create_issue]).content
  end

  it 'loads nothing when no tool matches' do
    assert_empty search('deploy', [create_issue]).loaded_tools
  end

  it 'loads the tools whose name or description holds a word of the query' do
    assert_equal [create_issue, search_docs],
                 search('create pages', [create_issue, list_issues, search_docs]).loaded_tools
  end

  it 'matches the query case-insensitively, splitting it on punctuation' do
    assert_equal [create_issue], search('CREATE_thing', [create_issue, search_docs]).loaded_tools
  end

  it 'ranks a tool matching by name above one matching by description' do
    by_description = tool('docs__find', 'Search the docs.')

    assert_equal [search_docs, by_description], search('search', [by_description, search_docs]).loaded_tools
  end

  it 'ranks a tool matching more words higher' do
    assert_equal [list_issues, create_issue], search('list issue', [create_issue, list_issues]).loaded_tools
  end

  it 'keeps the server order among equally good matches' do
    assert_equal [create_issue, list_issues], search('tracker', [create_issue, list_issues]).loaded_tools
  end

  it 'loads at most the limit' do
    deferred = Array.new(Riffer::Rig::Tools::McpSearch::LIMIT + 1) { |index| tool("web__t#{index}", 'A web tool.') }

    assert_equal deferred.first(Riffer::Rig::Tools::McpSearch::LIMIT), search('web', deferred).loaded_tools
  end
end
