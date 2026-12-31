# frozen_string_literal: true

require 'test_helper'

describe Riffer::Rig::Mcp::Declaration do
  let(:stdio) do
    Riffer::Rig::Mcp::Declaration.new(
      command: 'some-server', args: ['--x'], env: { 'FOO' => 'bar' }, auth: { api_key: ['MY_KEY'] }
    )
  end

  describe '.new' do
    it 'rejects a url and a command together' do
      assert_raises_with_message(ArgumentError, 'a declaration takes a url or a command, not both') do
        Riffer::Rig::Mcp::Declaration.new(url: 'https://x.test', command: 'x')
      end
    end

    it 'rejects neither a url nor a command' do
      assert_raises_with_message(ArgumentError, 'a declaration takes a url or a command') { Riffer::Rig::Mcp::Declaration.new }
    end
  end

  describe '#templates' do
    it 'returns the env of a stdio declaration' do
      assert_equal({ 'FOO' => 'bar' }, stdio.templates)
    end

    it 'returns the headers of a url declaration' do
      declaration = Riffer::Rig::Mcp::Declaration.new(url: 'https://x.test', headers: { 'A' => 'a' })

      assert_equal({ 'A' => 'a' }, declaration.templates)
    end
  end

  describe '#with_templates' do
    it 'replaces the env alone of a stdio declaration' do
      assert_equal stdio.to_h.merge(env: { 'B' => 'b' }), stdio.with_templates({ 'B' => 'b' }).to_h
    end

    it 'replaces the headers alone of a url declaration' do
      declaration = Riffer::Rig::Mcp::Declaration.new(url: 'https://x.test', headers: { 'A' => 'a' }, defer: true)

      assert_equal declaration.to_h.merge(headers: { 'B' => 'b' }), declaration.with_templates({ 'B' => 'b' }).to_h
    end
  end

  describe '#to_h' do
    it 'returns every field' do
      assert_equal(
        {
          url: nil, headers: {}, auth: { api_key: ['MY_KEY'] },
          command: 'some-server', args: ['--x'], env: { 'FOO' => 'bar' }, defer: false
        },
        stdio.to_h
      )
    end
  end
end
