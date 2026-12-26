# frozen_string_literal: true

class Riffer::Rig::Tools::Read < Riffer::Tool
  identifier 'read'
  description 'Read a file from the filesystem. Returns its contents with line numbers. ' \
              'Use offset/limit to read a slice of a large file. ' \
              'Read a file before editing it, and read rather than guess what a file contains.'

  DEFAULT_LIMIT = 2000 #: Integer

  params do
    required :path, :string, description: 'Path to the file (absolute, or relative to the working directory)'
    optional :offset, :integer, description: '1-based line number to start reading from'
    optional :limit, :integer, description: 'Maximum number of lines to read', default: DEFAULT_LIMIT
  end

  # @rbs context: Riffer::Agent::Context?
  # @rbs path: String
  # @rbs offset: Integer?
  # @rbs limit: Integer
  # @rbs return: Riffer::Tools::Response
  def call(context:, path:, offset: nil, limit: DEFAULT_LIMIT)
    resolved = File.expand_path(path, context&.[](:cwd))
    return error("File not found: #{path}", type: :not_found) unless File.file?(resolved)
    return error('offset must be >= 1', type: :invalid_argument) if offset && offset < 1

    start = offset ? offset - 1 : 0
    lines = File.readlines(resolved, chomp: true, encoding: Encoding::UTF_8)
    slice = (lines[start, limit] || []).map(&:scrub)

    numbered = slice.map.with_index do |line, i|
      format("%<lineno>6d\t%<text>s", lineno: start + i + 1, text: line)
    end

    text(numbered.join("\n"))
  end
end
