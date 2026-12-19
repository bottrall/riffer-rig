# frozen_string_literal: true

require 'fileutils'
require 'json'

class Riffer::Rig::Stores::JSONL
  HEADER_VERSION = 1 #: Integer

  ENTRY_TYPES = {
    Riffer::Rig::Stores::Header.type => Riffer::Rig::Stores::Header,
    Riffer::Rig::Stores::MessageEntry.type => Riffer::Rig::Stores::MessageEntry,
    Riffer::Rig::Stores::ModelEntry.type => Riffer::Rig::Stores::ModelEntry,
    Riffer::Rig::Stores::ReasoningEntry.type => Riffer::Rig::Stores::ReasoningEntry,
    Riffer::Rig::Stores::SkillEntry.type => Riffer::Rig::Stores::SkillEntry
  }.freeze #: Hash[String, Riffer::Rig::Stores::entry_type]

  CURRENT_OR_PARENT_DIRECTORY = /\A\.{1,2}\z/ #: Regexp

  private_constant :CURRENT_OR_PARENT_DIRECTORY

  # @rbs @home: String
  # @rbs @paths: Hash[String, String]

  # @rbs home: String
  # @rbs return: void
  def initialize(home: Dir.home)
    @home = home
    @paths = {}
  end

  # @rbs id: String
  # @rbs entry: Riffer::Rig::Stores::entry
  # @rbs return: void
  def append(id, entry)
    File.write(path_for(id, entry), "#{JSON.generate(entry.to_h)}\n", mode: 'a')
  end

  # @rbs id: String
  # @rbs return: Array[Riffer::Rig::Stores::entry]
  def read(id)
    path = find(id)
    return [] unless path

    File.foreach(path).filter_map { |line| entry_of(line) }
  end

  # @rbs cwd: String?
  # @rbs return: Array[::Riffer::Rig::Stores::Header]
  def list(cwd: nil)
    headers = Dir.glob(File.join(root, '*', '*.jsonl')).filter_map { |path| header_of(cache_path(path)) }
    cwd ? headers.select { |header| header.cwd == cwd } : headers
  end

  # @rbs id: String
  # @rbs return: void
  def delete(id)
    path = find(id)
    return unless path

    File.delete(path)
    @paths.delete(id)
  end

  private

  # @rbs return: String
  def root
    Riffer::Rig::Directories.riffer(@home, 'sessions')
  end

  # @rbs id: String
  # @rbs entry: Riffer::Rig::Stores::entry
  # @rbs return: String
  def path_for(id, entry)
    @paths.fetch(id) do
      path = entry.is_a?(Riffer::Rig::Stores::Header) ? new_path(id, entry.cwd) : find(id)
      raise ArgumentError, "no session file for #{id}" unless path

      @paths[id] = path
    end
  end

  # @rbs id: String
  # @rbs cwd: String
  # @rbs return: String
  def new_path(id, cwd)
    dir = File.join(root, slug(cwd))
    FileUtils.mkdir_p(dir)
    File.join(dir, "#{id}.jsonl")
  end

  # @rbs path: String
  # @rbs return: String
  def cache_path(path)
    @paths[File.basename(path, '.jsonl')] = path
  end

  # @rbs id: String
  # @rbs return: String?
  def find(id)
    @paths.fetch(id) do
      found = Dir.glob(File.join(root, '*', "#{id}.jsonl")).first
      @paths[id] = found if found
      found
    end
  end

  # @rbs cwd: String
  # @rbs return: String
  def slug(cwd)
    slug = cwd.gsub(/[^A-Za-z0-9._-]+/, '-').gsub(/\A-+|-+\z/, '')
    slug.empty? || slug.match?(CURRENT_OR_PARENT_DIRECTORY) ? '-' : slug
  end

  # @rbs path: String
  # @rbs return: ::Riffer::Rig::Stores::Header?
  def header_of(path)
    line = File.foreach(path).first
    hash = parse(line) if line
    return nil unless hash && hash[:type] == Riffer::Rig::Stores::Header.type

    Riffer::Rig::Stores::Header.from_hash(hash, updated: File.mtime(path))
  end

  # @rbs line: String
  # @rbs return: Riffer::Rig::Stores::entry?
  def entry_of(line)
    hash = parse(line)
    return nil unless hash

    ENTRY_TYPES[hash[:type]]&.from_hash(hash)
  end

  # @rbs line: String
  # @rbs return: Hash[Symbol, untyped]?
  def parse(line)
    parsed = JSON.parse(line, symbolize_names: true)
    parsed if parsed.is_a?(Hash)
  rescue JSON::ParserError
    nil
  end
end
