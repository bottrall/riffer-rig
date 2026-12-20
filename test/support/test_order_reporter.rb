# frozen_string_literal: true

class TestOrder::Reporter
  def initialize(io, root)
    @io = io
    @root = root
    @reached = {}
  end

  def start; end

  def prerecord(describe, name)
    test = TestOrder.locate(describe, name)
    return unless test

    lines = @reached[test] = []
    @trace = TracePoint.new(:line) { |point| lines << point.lineno if TestOrder.traced?(test, point) }
    @trace.enable
  end

  def record(_result)
    @trace&.disable
    @trace = nil
  end

  def report
    reached = @reached.reject { |_test, lines| lines.empty? }
    sources = reached.keys.map(&:source).uniq.to_h { |source| [source, File.read(source)] }
    @io.print(TestOrder.report(reached, sources, @root))
  end

  def passed? = true
end
