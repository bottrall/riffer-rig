# frozen_string_literal: true

require 'test_helper'
require 'stringio'
require_relative '../fixtures/test_order/lib/test_order_example'

describe TestOrder do
  def fixtures = File.expand_path('../fixtures/test_order', __dir__)

  def spec_name(index, name) = format('test_%<index>04d_%<name>s', index:, name:)

  def describe_class(
    desc,
    names = ['adds the prices'],
    file: "#{fixtures}/test/test_order_example_test.rb",
    superclass: Object
  )
    tests = names.map.with_index(1) { |name, index| "define_method(#{spec_name(index, name).inspect}) {}" }
    header = ["def self.desc = #{desc.inspect}", "def self.name = #{"TestOrderExample::#{desc}".inspect}"]
    Class.new(superclass).tap { |klass| klass.class_eval((header + tests).join("\n"), file, 1) }
  end

  def located(**fields)
    TestOrder::Test.new(
      describe: Object,
      name: spec_name(1, 'adds the prices'),
      file: 'root/test/till_test.rb',
      line: 1,
      source: "#{fixtures}/lib/test_order_example.rb",
      method_name: :total,
      singleton: true,
      **fields
    )
  end

  describe '.minitest_plugin_init' do
    it 'adds a reporter to the run' do
      Minitest.reporter = Minitest::CompositeReporter.new
      TestOrder.minitest_plugin_init(io: StringIO.new)

      assert_instance_of TestOrder::Reporter, Minitest.reporter.reporters.last
    ensure
      Minitest.reporter = nil
    end
  end

  describe '.locate' do
    def locate(describe) = TestOrder.locate(describe, spec_name(1, 'adds the prices'))

    it 'passes over a test outside a test/ directory' do
      assert_nil locate(describe_class('.total', file: "#{fixtures}/spec/test_order_example_spec.rb"))
    end

    it 'passes over a describe that names no method' do
      assert_nil locate(describe_class('totals'))
    end

    it 'maps the test file to its source in lib/' do
      assert_equal "#{fixtures}/lib/test_order_example.rb", locate(describe_class('.total')).source
    end

    it 'takes the method from the describe a describe is nested in' do
      assert_equal :total, locate(describe_class('when empty', superclass: describe_class('.total'))).method_name
    end

    it 'reads a dot as a singleton method' do
      assert_predicate locate(describe_class('.total')), :singleton
    end

    it 'reads a hash as an instance method' do
      refute_predicate locate(describe_class('#total')), :singleton
    end
  end

  describe '.traced?' do
    def traced?(test, &)
      traced = []
      TracePoint.new(:line) { |point| traced << TestOrder.traced?(test, point) }.enable(&)
      traced.any?
    end

    it 'passes over a line in another file' do
      refute traced?(located(source: 'lib/other.rb')) { TestOrderExample.total([1]) }
    end

    it 'passes over a line of another method' do
      refute traced?(located(method_name: :count)) { TestOrderExample.total([1]) }
    end

    it 'passes over an instance call to a singleton method' do
      refute traced?(located) { Object.new.extend(TestOrderExample).total([1]) }
    end

    it 'traces a line of the method' do
      assert traced?(located) { TestOrderExample.total([1]) }
    end
  end

  describe '.report' do
    let(:till) { Class.new { def self.name = 'Till::.total' } }

    def total = "module Till\n  def self.total(prices)\n    return 0 if prices.empty?\n\n    prices.sum\n  end\nend\n"

    def report(*reached, source: total) = TestOrder.report(reached.to_h, { 'root/lib/till.rb' => source }, 'root')

    def reach(line, lines, name = 'a test', describe: till)
      [located(describe:, name: spec_name(line, name), line:, source: 'root/lib/till.rb'), lines]
    end

    it 'reports nothing when the tests follow the method' do
      assert_empty report(reach(1, [3]), reach(2, [3, 5]))
    end

    it 'orders the tests as they are written, not as they ran' do
      assert_empty report(reach(2, [3, 5]), reach(1, [3]))
    end

    it 'orders tests written on one line by the order they are defined' do
      first = [located(describe: till, name: spec_name(1, 'returns 0'), source: 'root/lib/till.rb'), [3]]
      second = [located(describe: till, name: spec_name(2, 'adds them'), source: 'root/lib/till.rb'), [3, 5]]

      assert_empty report(second, first)
    end

    it 'lets tests that stop on the same line tie' do
      assert_empty report(reach(1, [3]), reach(2, [3]))
    end

    it 'compares tests only with the others in their describe' do
      assert_empty report(reach(1, [3, 5]), reach(2, [3], describe: Class.new))
    end

    it 'prints the order to follow when it differs' do
      expected = 'test/till_test.rb: order the tests in Till::.total by the furthest line of .total in ' \
                 "lib/till.rb each one reaches, refusals and early returns first:\n  " \
                 "line 3: returns 0 for no prices\n  line 5: adds them\n"

      assert_equal expected, report(reach(1, [3, 5], 'adds them'), reach(2, [3], 'returns 0 for no prices'))
    end

    it 'passes over a method of the same name with an empty body' do
      empty = "#{total}module Other\n  def self.total; end\nend\n"

      assert_empty report(reach(1, [3]), reach(2, [3, 5]), source: empty)
    end

    describe 'with a method that ends in a case' do
      def size
        "module Till\n  def self.total(prices)\n    return :none if prices.empty?\n\n    case prices.sum\n    " \
          "when ...10 then :small\n    else :large\n    end\n  end\nend\n"
      end

      it 'lets the tests of its arms tie' do
        assert_empty report(reach(1, [3, 5, 7]), reach(2, [3, 5, 6]), source: size)
      end

      it 'lets the tests of its arms tie when the case pattern-matches' do
        matching = size.sub('when ...10', 'in ...10')

        assert_empty report(reach(1, [3, 5, 7]), reach(2, [3, 5, 6]), source: matching)
      end

      it 'orders a test that stops before it first' do
        refute_empty report(reach(1, [3, 5, 6]), reach(2, [3]), source: size)
      end

      it 'lets the tests of its arms tie when the method rescues' do
        rescuing = size.sub("    end\n  end\n", "    end\n  rescue TypeError\n    :none\n  end\n")

        assert_empty report(reach(1, [3, 5, 7]), reach(2, [3, 5, 6]), source: rescuing)
      end
    end
  end

  describe TestOrder::Reporter do
    let(:io) { StringIO.new }

    let(:reporter) { TestOrder::Reporter.new(io, fixtures) }

    def report_on(describe, tests)
      tests.each.with_index(1) do |(name, body), index|
        reporter.prerecord(describe, spec_name(index, name))
        body.call
        reporter.record(nil)
      end
      reporter.report
      io.string
    end

    describe '#prerecord' do
      it 'traces nothing for a test it cannot locate' do
        assert_empty report_on(describe_class('totals'), 'adds the prices' => -> { TestOrderExample.total([1]) })
      end
    end

    describe '#report' do
      it 'passes over a test that never reaches its method' do
        assert_empty report_on(describe_class('.total'), 'adds the prices' => -> {})
      end

      it 'prints the order the tests it traced should follow' do
        tests = { 'adds the prices' => -> { TestOrderExample.total([1, 2]) },
                  'returns 0 for no prices' => -> { TestOrderExample.total([]) } }

        assert_includes report_on(describe_class('.total', tests.keys), tests),
                        "  line 7: returns 0 for no prices\n  line 9: adds the prices\n"
      end
    end

    describe '#passed?' do
      it 'never fails the run' do
        assert_predicate reporter, :passed?
      end
    end
  end
end
