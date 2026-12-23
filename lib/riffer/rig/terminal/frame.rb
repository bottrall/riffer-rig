# frozen_string_literal: true

require 'io/console'

class Riffer::Rig::Terminal::Frame
  Meters = Data.define(
    :tally, #: ^() -> Riffer::Providers::TokenUsage?
    :reasoning #: ^() -> String?
  )

  PROMPT = '›' #: String

  PROMPT_COLUMNS = 2 #: Integer

  INDENT = ' ' * PROMPT_COLUMNS #: String

  STATUS_INDENT = '  ' #: String

  CURSOR_CELL = ' ' #: String

  QUEUED_GAP = "#{CURSOR_CELL}  ".freeze #: String

  INPUT_ROWS = 8 #: Integer

  PEEK_ROWS = 8 #: Integer

  PALETTE_ROWS = 8 #: Integer

  SELECTED = '▸' #: String

  DESCRIPTION_GAP = '  ' #: String

  ERASE_BELOW = "\r\e[J" #: String

  LOADING = 'loading…' #: String

  SPACER = "\r\n" #: String

  CURSOR = "\uE000" #: String

  # @rbs @io: IO
  # @rbs @theme: Riffer::Rig::Terminal::Theme
  # @rbs @editor: Riffer::Rig::Terminal::LineEditor
  # @rbs @completion: Riffer::Rig::Terminal::Autocomplete?
  # @rbs @status: String
  # @rbs @hint: String?
  # @rbs @queued: Integer
  # @rbs @jobs: Integer
  # @rbs @peek: String
  # @rbs @rows_above: Integer
  # @rbs @height: Integer
  # @rbs @width: Integer
  # @rbs @active: bool
  # @rbs @loading: bool
  # @rbs @loading_line: String
  # @rbs @meters: Riffer::Rig::Terminal::Frame::Meters?
  # @rbs @now: ^() -> Time
  # @rbs @mutex: Mutex
  # @rbs @previous_resize: Signal::trap_command

  # @rbs io: IO
  # @rbs return: [Integer, Integer]?
  def self.measure(io)
    return nil unless io.tty?

    size = io.winsize
    # A pty can report zero columns: https://github.com/python/cpython/issues/86340
    size[1].positive? ? size : nil
  rescue SystemCallError
    nil
  end

  # @rbs io: IO
  # @rbs theme: Riffer::Rig::Terminal::Theme
  # @rbs editor: Riffer::Rig::Terminal::LineEditor
  # @rbs loading: bool
  # @rbs now: ^() -> Time
  # @rbs return: void
  def initialize(io:, theme:, editor: Riffer::Rig::Terminal::LineEditor.new, loading: false, now: -> { Time.now })
    @io = io
    @theme = theme
    @editor = editor
    @completion = nil
    @status = ''
    @hint = nil
    @queued = 0
    @jobs = 0
    @peek = ''
    @rows_above = 0
    @height = 0
    @width = 0
    @active = false
    @loading = loading
    @loading_line = LOADING
    @meters = nil
    @now = now
    @mutex = Mutex.new
    @previous_resize = nil
  end

  # @rbs return: void
  def start
    @mutex.synchronize do
      size = measure
      return unless size

      @height, @width = size
      @active = true
      draw
    end
    @previous_resize = Signal.trap('WINCH') { resize_outside_trap_context }
  end

  # @rbs content: String
  # @rbs return: void
  def append(content)
    lines = content.end_with?("\n") ? content : "#{content}\n"
    @mutex.synchronize do
      @loading = false
      @active ? draw("#{erase}#{lines.gsub(/\r?\n/, "\r\n")}") : write(lines)
    end
  end

  # @rbs editor: Riffer::Rig::Terminal::LineEditor
  # @rbs return: void
  def input(editor)
    @mutex.synchronize do
      @editor = editor
      @completion = nil
      redraw
    end
  end

  # @rbs completion: Riffer::Rig::Terminal::Autocomplete
  # @rbs return: void
  def complete(completion)
    @mutex.synchronize do
      @editor = completion.editor
      @completion = completion
      redraw
    end
  end

  # @rbs status: String
  # @rbs return: void
  def status(status)
    @mutex.synchronize do
      @status = status
      redraw
    end
  end

  # @rbs line: String
  # @rbs return: void
  def loading(line)
    @mutex.synchronize do
      @loading_line = line
      redraw if @loading
    end
  end

  # @rbs return: bool
  def loading?
    @mutex.synchronize { @loading }
  end

  # @rbs hint: String?
  # @rbs return: void
  def hint(hint)
    @mutex.synchronize do
      @hint = hint
      redraw
    end
  end

  # @rbs count: Integer
  # @rbs return: void
  def queued(count)
    @mutex.synchronize do
      @queued = count
      redraw
    end
  end

  # @rbs count: Integer
  # @rbs return: void
  def jobs(count)
    @mutex.synchronize do
      @jobs = count
      redraw
    end
  end

  # @rbs tally: ^() -> Riffer::Providers::TokenUsage?
  # @rbs reasoning: ^() -> String?
  # @rbs return: void
  def session(tally:, reasoning:)
    @mutex.synchronize do
      @meters = Meters.new(tally: tally, reasoning: reasoning)
      redraw
    end
  end

  # @rbs return: void
  def idle_tick
    @mutex.synchronize do
      redraw if idle_meters
    end
  end

  # @rbs return: Integer
  def status_room
    @mutex.synchronize { [(@width - 1) - STATUS_INDENT.size, 0].max }
  end

  # @rbs return: Integer
  def job_count
    @mutex.synchronize { @jobs }
  end

  # @rbs return: String?
  def reasoning
    @mutex.synchronize { @meters&.then { |meters| meters.reasoning.call } }
  end

  # @rbs content: String
  # @rbs return: void
  def peek(content)
    @mutex.synchronize do
      @peek = content
      redraw
    end
  end

  # @rbs return: void
  def stop
    @mutex.synchronize do
      return unless @active

      @active = false
      @loading = false
      write(erase)
    end
    Signal.trap('WINCH', @previous_resize)
  end

  # @rbs return: [Integer, Integer]?
  def measure
    self.class.measure(@io)
  end

  # @rbs return: Integer?
  def width
    measure&.last
  end

  private

  # @rbs return: Thread
  def resize_outside_trap_context
    Thread.new { resize }
  end

  # @rbs return: void
  def resize
    @mutex.synchronize do
      @height, @width = measure || [@height, @width]
      redraw
    end
  end

  # @rbs return: void
  def redraw
    draw(erase) if @active
  end

  # @rbs return: String
  def erase
    @rows_above.zero? ? ERASE_BELOW : "\e[#{@rows_above}A#{ERASE_BELOW}"
  end

  # @rbs before: String
  # @rbs return: void
  def draw(before = '')
    return draw_loading(before) if @loading

    shown, row, column = input_rows
    above = [@height - shown.size - 3, 0].max
    palette = palette_rows([above, PALETTE_ROWS].min)
    spacer = @height >= shown.size + 3 ? [SPACER] : [] #: Array[String]
    lead = spacer + peek_rows([above - palette.size, PEEK_ROWS].min) + palette
    write("#{before}#{lead.join}#{footer(shown, row, column)}")
    @rows_above = lead.size + row
  end

  # @rbs before: String
  # @rbs return: void
  def draw_loading(before)
    line = "#{STATUS_INDENT}#{@theme.dim(@loading_line)}"
    write("#{before}#{Riffer::Rig::Terminal::Columns.head(line, @width - 1)}")
  end

  # @rbs limit: Integer
  # @rbs return: Array[String]
  def peek_rows(limit)
    room = @width - 1
    wrapper = Riffer::Rig::Terminal::Wrapper.new(width: room, indent: STATUS_INDENT.size)
    lines_that_can_show = @peek.lines.last(limit).join
    "#{wrapper << lines_that_can_show}#{wrapper.flush}".lines(chomp: true).last(limit).map do |row|
      "#{@theme.dim(Riffer::Rig::Terminal::Columns.head(row, room))}\r\n"
    end
  end

  # @rbs limit: Integer
  # @rbs return: Array[String]
  def palette_rows(limit)
    completion = @completion
    return [] unless completion

    first = [completion.index - limit + 1, 0].max
    shown = completion.matches.drop(first).first(limit)
    width = Riffer::Rig::Terminal::Help.width(shown)
    shown.map.with_index do |command, offset|
      palette_row(command, width, chosen: first + offset == completion.index)
    end
  end

  # @rbs command: Riffer::Rig::Terminal::Autocomplete::_Entry
  # @rbs width: Integer
  # @rbs chosen: bool
  # @rbs return: String
  def palette_row(command, width, chosen:)
    name = Riffer::Rig::Terminal::Help.label(command, width)
    about = Riffer::Rig::Terminal::Help.about(command)
    label = chosen ? "#{SELECTED} #{@theme.pink(name)}" : "#{STATUS_INDENT}#{name}"
    "#{Riffer::Rig::Terminal::Columns.head("#{label}#{DESCRIPTION_GAP}#{@theme.dim(about)}", @width - 1)}\r\n"
  end

  # @rbs return: [Array[String], Integer, Integer]
  def input_rows
    return cut_prompt if typing < 1

    # The last column stays empty, because a glyph there leaves the cursor in a
    # deferred wrap, which terminals resolve differently:
    # https://github.com/mattiase/wraptest#actual-hardware-and-emulators
    wrapper = Riffer::Rig::Terminal::Wrapper.new(width: @width - 1, indent: PROMPT_COLUMNS, verbatim: true)
    wrapped = "#{wrapper << "#{@editor.printable_before}#{CURSOR}#{@editor.printable_after}"}#{wrapper.flush}"
    rows = wrapped.lines(chomp: true)
    row = rows.index { |line| line.include?(CURSOR) } || 0
    prefix = rows.fetch(row).partition(CURSOR).first.delete_prefix(INDENT)
    column = PROMPT_COLUMNS + Riffer::Rig::Terminal::Columns.width(prefix)

    first = (rows.size - input_cap).clamp(0, row)
    shown = rows.drop(first).take(input_cap).map do |line|
      line.delete_prefix(INDENT).sub(CURSOR, '')
    end
    row -= first
    shown[row] = ghosted(shown.fetch(row))
    last = shown.last
    chip = chip(typing, Riffer::Rig::Terminal::Columns.width(last))
    shown[-1] = chip.empty? ? last : "#{last}#{' ' * (typing - Riffer::Rig::Terminal::Columns.width(last) - Riffer::Rig::Terminal::Columns.width(chip))}#{chip}"
    prompted = shown.map.with_index do |line, offset|
      if (first + offset).zero?
        "#{@theme.pink(PROMPT)} #{line}"
      else
        "#{INDENT}#{line}"
      end
    end
    [prompted, row, column]
  end

  # @rbs return: Integer
  def input_cap
    (@height - 2).clamp(1, INPUT_ROWS)
  end

  # @rbs line: String
  # @rbs return: String
  def ghosted(line)
    ghost = Riffer::Rig::Terminal::Columns.head(
      @completion&.ghost.to_s,
      typing - Riffer::Rig::Terminal::Columns.width(line)
    )
    "#{line}#{@theme.dim(ghost) unless ghost.empty?}"
  end

  # @rbs return: Integer
  def typing
    @width - 1 - PROMPT_COLUMNS
  end

  # @rbs return: [Array[String], Integer, Integer]
  def cut_prompt
    room = @width - 1
    [[Riffer::Rig::Terminal::Columns.head("#{@theme.pink(PROMPT)} ", room)], 0, room]
  end

  # @rbs rows: Array[String]
  # @rbs row: Integer
  # @rbs column: Integer
  # @rbs return: String
  def footer(rows, row, column)
    "#{rows.join("\r\n")}\r\n\r\n#{status_line(@width - 1)}\e[#{rows.size - row + 1}A\e[#{column + 1}G"
  end

  # @rbs typing: Integer
  # @rbs text: Integer
  # @rbs return: String
  def chip(typing, text)
    return '' if @queued.zero?

    label = "· #{@queued} queued"
    return '' if QUEUED_GAP.size + label.size + text > typing

    "#{QUEUED_GAP}#{@theme.dim(label)}"
  end

  # @rbs room: Integer
  # @rbs return: String
  def status_line(room)
    meters = idle_meters
    shown = meters ? idle_bar(meters, [room - STATUS_INDENT.size, 0].max) : (@hint || @status)
    Riffer::Rig::Terminal::Columns.head("#{STATUS_INDENT}#{shown}", room)
  end

  # @rbs return: Riffer::Rig::Terminal::Frame::Meters?
  def idle_meters
    @meters if !@loading && @hint.nil? && @status.empty?
  end

  # @rbs meters: Riffer::Rig::Terminal::Frame::Meters
  # @rbs room: Integer
  # @rbs return: String
  def idle_bar(meters, room)
    usage = meters.tally.call
    Riffer::Rig::Terminal::StatusBar.idle(
      reasoning: meters.reasoning.call,
      clock: @now.call.strftime('%H:%M'),
      up_tokens: usage&.input_tokens || 0,
      down_tokens: usage&.output_tokens || 0,
      cost: usage&.cost || 0.0,
      jobs: @jobs,
      theme: @theme,
      room: room
    )
  end

  # @rbs bytes: String
  # @rbs return: void
  def write(bytes)
    @io.print(bytes)
    @io.flush
  end
end
