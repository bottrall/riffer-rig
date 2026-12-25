# frozen_string_literal: true

require 'fileutils'

class Riffer::Rig::Tools::Write < Riffer::Tool
  identifier 'write'
  description 'Write content to a file, creating it (and any parent directories) or overwriting it. ' \
              'Use this for new files or full rewrites; prefer edit for changes to an existing file.'

  params do
    required :path, :string, description: 'Path to the file (absolute, or relative to the working directory)'
    required :content, :string, description: 'The full content to write to the file'
  end

  # @rbs context: Riffer::Agent::Context?
  # @rbs path: String
  # @rbs content: String
  # @rbs return: Riffer::Tools::Response
  def call(context:, path:, content:)
    resolved = File.expand_path(path, context&.[](:cwd))
    FileUtils.mkdir_p(File.dirname(resolved))
    File.write(resolved, content)

    text("Wrote #{content.bytesize} bytes to #{path}")
  end
end
