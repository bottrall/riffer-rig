# frozen_string_literal: true

require 'test_helper'
require_relative '../../../support/processes'
require_relative '../../../support/stdio_server'

describe Riffer::Rig::Mcp::Stdio do
  include Processes
  include StdioServer

  before do
    @cwd = File.realpath(Dir.mktmpdir)
    @opened = []
  end

  after do
    @opened.each(&:close)
    FileUtils.remove_entry(@cwd)
  end

  def stdio(command: stdio_command, args: stdio_args, env: {}, **)
    Riffer::Rig::Mcp::Stdio.new(command: command, args: args, env: env, cwd: @cwd, **).tap { |opened| @opened << opened }
  end

  def write_executable(name)
    path = File.join(@cwd, name)
    File.write(path, "#!/bin/sh\nexec '#{stdio_command}' #{stdio_args.join(' ')}\n")
    File.chmod(0o755, path)
  end

  def time_out(server)
    server.tools('local')
  rescue Timeout::Error
    nil
  end

  def call(tools, name, **)
    tools.find { |tool| tool.name == "local__#{name}" }.new.call(context: nil, **).content
  end

  describe '#tools' do
    it 'refuses a command missing from the PATH' do
      assert_raises_with_message(
        Riffer::Rig::Mcp::Stdio::NotExecutableError, 'no-such-server is not an executable command'
      ) { stdio(command: 'no-such-server').tools('local') }
    end

    it 'refuses a path that is not executable' do
      File.write(File.join(@cwd, 'server'), '')

      assert_raises_with_message(
        Riffer::Rig::Mcp::Stdio::NotExecutableError, './server is not an executable command'
      ) { stdio(command: './server').tools('local') }
    end

    it 'gives up on a server that does not answer in time' do
      silent = stdio(args: stdio_args('--silent'), start_seconds: 0.5)

      assert_raises_with_message(Timeout::Error, 'it did not answer within 0.5 seconds') { silent.tools('local') }
    end

    it 'stops a server that does not answer in time' do
      pid_file = File.join(@cwd, 'pid')
      silent = stdio(args: stdio_args('--silent'), env: { 'PID_FILE' => pid_file }, start_seconds: 1)
      time_out(silent)

      refute alive?(Integer(File.read(pid_file)))
    end

    it 'finds a command in the inherited PATH' do
      args = ['-c', 'exec "$@"', 'sh', stdio_command, *stdio_args]

      assert_equal 4, stdio(command: 'sh', args: args).tools('local').length
    end

    it 'finds a command in the PATH of its env' do
      write_executable('server')

      assert_equal 4, stdio(command: 'server', env: { 'PATH' => "#{@cwd}:/usr/bin:/bin" }).tools('local').length
    end

    it 'finds a relative command in the working directory' do
      write_executable('server')

      assert_equal 4, stdio(command: './server').tools('local').length
    end

    it 'builds a tool class per server tool' do
      assert_equal %w[local__echo local__pid local__cwd local__token], stdio.tools('local').map(&:name)
    end

    it 'builds tools that call the server' do
      assert_equal 'hi', call(stdio.tools('local'), 'echo', text: 'hi')
    end

    it 'runs the server in the working directory' do
      assert_equal @cwd, call(stdio.tools('local'), 'cwd')
    end

    it 'gives the server its env' do
      assert_equal 'secret', call(stdio(env: { 'TOKEN' => 'secret' }).tools('local'), 'token')
    end
  end

  describe '#close' do
    it 'stops the server' do
      server = stdio
      pid = Integer(call(server.tools('local'), 'pid'))
      server.close

      refute alive?(pid)
    end
  end
end
