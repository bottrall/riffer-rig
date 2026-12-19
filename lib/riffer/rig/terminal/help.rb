# frozen_string_literal: true

module Riffer::Rig::Terminal::Help
  extend self

  POINTER = "In the terminal, typing / opens a palette of these; the input line's keys are at " \
            'https://riffer.bottrall.dev/guides/terminal/' #: String

  COLUMN_GAP = '  ' #: String

  # @rbs commands: Array[Riffer::Rig::Terminal::Autocomplete::_Entry]
  # @rbs return: String
  def call(commands)
    sorted = commands.sort_by(&:name)
    width = width(sorted)
    rows = sorted.map { |command| "#{label(command, width)}#{COLUMN_GAP}#{about(command)}" }
    [*rows, '', POINTER].join("\n")
  end

  # @rbs commands: Array[Riffer::Rig::Terminal::Autocomplete::_Entry]
  # @rbs return: Integer
  def width(commands)
    commands.map { |command| Riffer::Rig::Terminal::Columns.width(command.name) }.max.to_i
  end

  # @rbs command: Riffer::Rig::Terminal::Autocomplete::_Entry
  # @rbs width: Integer
  # @rbs return: String
  def label(command, width)
    padding = ' ' * (width - Riffer::Rig::Terminal::Columns.width(command.name))
    "#{Riffer::Rig::Terminal::Autocomplete::TRIGGER}#{command.name}#{padding}"
  end

  # @rbs command: Riffer::Rig::Terminal::Autocomplete::_Entry
  # @rbs return: String
  def about(command)
    command.description.gsub(/[[:cntrl:]]+/, ' ').strip
  end
end
