# frozen_string_literal: true

require 'rbconfig'

module StdioServer
  SCRIPT = File.expand_path('../fixtures/mcp_stdio_server.rb', __dir__) #: String

  def stdio_command
    RbConfig.ruby
  end

  def stdio_args(*flags)
    ['--disable-gems', SCRIPT, *flags]
  end
end
