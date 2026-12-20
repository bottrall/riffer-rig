# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Tools::McpSearch do
  def tool(name, description)
    Class.new(Riffer::Tool) do
      identifier name
      description description
    end
  end

  def search(query, deferred, **)
    context = Riffer::Agent::Context.new({})
    context.deferred_tools = deferred
    Riffer::Rig::Tools::McpSearch.new.call(context: context, query: query, **)
  end

  let(:create_issue) { tool('tracker__create_issue', 'Opens a new issue.') }
  let(:list_issues) { tool('tracker__list_issues', 'Lists the open issues.') }
  let(:search_docs) { tool('docs__search', 'Finds pages in the docs.') }
  let(:ping) { tool('web__ping', 'Pings the server.') }
  let(:web_pages) { tool('search__web_pages', 'Searches web pages.') }

  it 'refuses a limit below 1' do
    assert_equal 'limit must be >= 1', search('issue', [create_issue], limit: 0).content
  end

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

  it 'loads at most the default limit' do
    deferred = Array.new(Riffer::Rig::Tools::McpSearch::DEFAULT_LIMIT + 1) { |index| tool("web__t#{index}", 'A web tool.') }

    assert_equal deferred.first(Riffer::Rig::Tools::McpSearch::DEFAULT_LIMIT), search('web', deferred).loaded_tools
  end

  it 'loads at most the limit it is given' do
    assert_equal [create_issue], search('tracker', [create_issue, list_issues], limit: 1).loaded_tools
  end

  it 'loads a tool named exactly in the query ahead of better matches' do
    assert_equal [ping], search('web__ping search web pages', [web_pages, ping], limit: 1).loaded_tools
  end

  it 'fills the rest of the limit with the best matches after the named tools' do
    assert_equal [ping, web_pages], search('web__ping search web pages', [web_pages, ping], limit: 2).loaded_tools
  end

  it 'loads every named tool even past the limit' do
    assert_equal [create_issue, list_issues],
                 search(
                   'tracker__create_issue, tracker__list_issues',
                   [create_issue, list_issues],
                   limit: 1
                 ).loaded_tools
  end
end
