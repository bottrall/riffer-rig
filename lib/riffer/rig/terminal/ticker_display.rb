# frozen_string_literal: true

class Riffer::Rig::Terminal::TickerDisplay
  STOPPING = 'stopping…' #: String

  # @rbs @frame: Riffer::Rig::Terminal::Frame
  # @rbs @theme: Riffer::Rig::Terminal::Theme
  # @rbs @peek: Riffer::Rig::Terminal::Peek
  # @rbs @catalog: ::Riffer::Catalog
  # @rbs @clock: ^() -> Float
  # @rbs @mutex: Mutex
  # @rbs @buffer: Riffer::Rig::Terminal::TurnBuffer
  # @rbs @ticker: Riffer::Rig::Terminal::Ticker?

  # @rbs frame: Riffer::Rig::Terminal::Frame
  # @rbs theme: Riffer::Rig::Terminal::Theme
  # @rbs peek: Riffer::Rig::Terminal::Peek
  # @rbs catalog: ::Riffer::Catalog
  # @rbs clock: ^() -> Float
  # @rbs return: void
  def initialize(frame:, theme:, peek:, catalog:, clock:)
    @frame = frame
    @theme = theme
    @peek = peek
    @catalog = catalog
    @clock = clock
    @mutex = Mutex.new
    @buffer = Riffer::Rig::Terminal::TurnBuffer.new(clock: clock)
    @ticker = nil
  end

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs return: void
  def start(runtime)
    buffer = Riffer::Rig::Terminal::TurnBuffer.new(clock: @clock)
    ticker = Riffer::Rig::Terminal::Ticker.new(
      footer: @frame,
      theme: @theme,
      buffer: buffer,
      rates: @catalog.rates_for(runtime.model)
    )
    @mutex.synchronize do
      @buffer = buffer
      @ticker = ticker
      @peek.watch(buffer)
      ticker.start
    end
  end

  # @rbs event: ::Riffer::StreamEvents::Base | Riffer::Rig::Events::_Event
  # @rbs return: void
  def absorb(event)
    running_ticker.absorb(event)
    @peek.refresh
  end

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs return: void
  def cancel(runtime)
    @mutex.synchronize do
      ticker = @ticker
      return unless ticker

      ticker.stop
      @frame.status(@theme.dim(STOPPING))
      runtime.cancel
    end
  end

  # @rbs runtime: Riffer::Rig::Runtime
  # @rbs return: void
  def finish(runtime)
    @mutex.synchronize do
      @ticker&.stop
      @ticker = nil
    end
    @peek.unwatch
    return unless @buffer.ended?

    report = Riffer::Rig::Terminal::TurnReport.call(@buffer, runtime.tally, theme: @theme, width: @frame.width)
    @frame.append(report)
  end

  private

  # @rbs return: Riffer::Rig::Terminal::Ticker
  def running_ticker
    @ticker || raise('no turn is running')
  end
end
