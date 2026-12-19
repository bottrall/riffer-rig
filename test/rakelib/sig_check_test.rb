# frozen_string_literal: true

require 'test_helper'
require_relative '../../rakelib/sig_check'

describe SigCheck do
  describe '.reopened_data_classes' do
    def point = "module Shop\n  class Point < Data\n  end\nend\n"

    def reopened(files) = SigCheck.reopened_data_classes(files)

    def reopen_message(at, data_class: 'sig/generated/shop/point.rbs:2')
      "#{at}: declares Shop::Point again, but #{data_class} declares it `< Data`. Steep can't see what a " \
        'reopened `Data.define` record adds: use a plain class instead, frozen when nothing changes, with ' \
        'typed readers and a typed `initialize`.'
    end

    it 'passes a class declared twice that is not a Data class' do
      assert_empty reopened(
        'sig/generated/shop/point.rbs' => "module Shop\n  class Point < Base\n  end\nend\n",
        'sig/manual/shop/point.rbs' => "class Shop::Point\nend\n"
      )
    end

    it 'passes a Data class declared once' do
      assert_empty reopened('sig/generated/shop/point.rbs' => point)
    end

    it 'passes a class of the same name in another namespace' do
      assert_empty reopened(
        'sig/generated/shop/point.rbs' => point,
        'sig/manual/map/point.rbs' => "module Map\n  class Point\n  end\nend\n"
      )
    end

    it 'flags a Data class reopened in another file' do
      assert_equal [reopen_message('sig/manual/shop/point.rbs:1')],
                   reopened(
                     'sig/generated/shop/point.rbs' => point,
                     'sig/manual/shop/point.rbs' => "class Shop::Point\nend\n"
                   )
    end

    it 'flags a Data class reopened in the same file' do
      reopening = <<~RBS
        module Shop
          class Point < Data
          end
          class Point
          end
        end
      RBS

      assert_equal [reopen_message('sig/generated/shop/point.rbs:4')],
                   reopened('sig/generated/shop/point.rbs' => reopening)
    end

    it 'flags a Data class declared again as a module' do
      assert_equal [reopen_message('sig/manual/shop/point.rbs:1')],
                   reopened(
                     'sig/generated/shop/point.rbs' => point,
                     'sig/manual/shop/point.rbs' => "module Shop::Point\nend\n"
                   )
    end

    it 'flags a class declared `< ::Data` by its absolute name' do
      assert_equal [reopen_message('sig/manual/shop/point.rbs:1', data_class: 'sig/generated/shop/point.rbs:1')],
                   reopened(
                     'sig/generated/shop/point.rbs' => "class Shop::Point < ::Data\nend\n",
                     'sig/manual/shop/point.rbs' => "class ::Shop::Point\nend\n"
                   )
    end
  end

  describe '.untyped_tagged_parameters' do
    def untyped(method, tag)
      SigCheck.untyped_tagged_parameters('sig/generated/shop.rbs' => "class Shop\n  # #{tag}\n  #{method}\nend\n")
    end

    def untyped_message(tag, name, advice, method: 'Shop#call')
      "sig/generated/shop.rbs:3: #{method} has `# @rbs #{tag}`, but rbs-inline generated `#{name}` as `untyped`. " \
        "#{advice}"
    end

    def rename(name) = "rbs-inline reads `#{name}` in a tag as a keyword: rename the parameter."

    it 'passes a method whose parameters are untyped as a whole' do
      assert_empty untyped('def call: (?) -> void', '@rbs out: String')
    end

    it 'passes a method with no comment' do
      assert_empty SigCheck.untyped_tagged_parameters(
        'sig/generated/shop.rbs' => "class Shop\n  def call: (untyped out) -> void\nend\n"
      )
    end

    it 'passes a parameter its tag types `untyped`' do
      assert_empty untyped('def call: (untyped out) -> void', '@rbs out: untyped -- anything')
    end

    it 'passes an untyped parameter that has no tag' do
      assert_empty untyped('def call: (untyped out) -> void', '@rbs other: String')
    end

    it 'passes a parameter generated with its tag\'s type' do
      assert_empty untyped('def call: (String name) -> void', '@rbs name: String -- the name')
    end

    it 'passes a typed block with a block tag' do
      assert_empty untyped('def call: () { (String) -> void } -> void', '@rbs &out: (String) -> void')
    end

    it 'passes a block its tag types `(?) -> untyped`, as rbs-inline generated it' do
      assert_empty untyped('def call: () ?{ (?) -> untyped } -> void', '@rbs &out: ? (?) -> untyped')
    end

    it 'passes a return tag beside an untyped block' do
      assert_empty untyped('def call: () ?{ (?) -> untyped } -> void', '@rbs return: void')
    end

    it 'flags an untyped block with a typed block tag' do
      assert_equal [untyped_message('&out: (String) -> void', 'out', rename('out'))],
                   untyped('def call: () ?{ (?) -> untyped } -> void', '@rbs &out: (String) -> void')
    end

    it 'flags an untyped required positional parameter with a typed tag' do
      assert_equal [untyped_message('out: String', 'out', rename('out'))],
                   untyped('def call: (untyped out) -> void', '@rbs out: String')
    end

    it 'flags an untyped optional positional parameter with a typed tag' do
      assert_equal [untyped_message('out: String', 'out', rename('out'))],
                   untyped('def call: (?untyped out) -> void', '@rbs out: String')
    end

    it 'flags an untyped trailing positional parameter with a typed tag' do
      assert_equal [untyped_message('out: String', 'out', rename('out'))],
                   untyped('def call: (*String rest, untyped out) -> void', '@rbs out: String')
    end

    it 'flags an untyped required keyword with a typed tag' do
      assert_equal [untyped_message('out: String', 'out', rename('out'))],
                   untyped('def call: (out: untyped) -> void', '@rbs out: String')
    end

    it 'flags an untyped optional keyword with a typed tag' do
      assert_equal [untyped_message('out: String', 'out', rename('out'))],
                   untyped('def call: (?out: untyped) -> void', '@rbs out: String')
    end

    it 'flags an untyped rest parameter with a typed tag' do
      assert_equal [untyped_message('*out: String', 'out', rename('out'))],
                   untyped('def call: (*untyped out) -> void', '@rbs *out: String')
    end

    it 'flags an untyped rest keyword with a typed tag' do
      assert_equal [untyped_message('**out: String', 'out', rename('out'))],
                   untyped('def call: (**untyped out) -> void', '@rbs **out: String')
    end

    it 'names a singleton method with a dot' do
      assert_equal [untyped_message('out: String', 'out', rename('out'), method: 'Shop.call')],
                   untyped('def self.call: (untyped out) -> void', '@rbs out: String')
    end

    it 'names a method by its owner nested in a module' do
      assert_equal ['sig/generated/shop.rbs:4: Shop::Till#call has `# @rbs out: String`, but rbs-inline ' \
                    "generated `out` as `untyped`. #{rename('out')}"],
                   SigCheck.untyped_tagged_parameters(
                     'sig/generated/shop.rbs' => "module Shop\n  class Till\n    # @rbs out: String\n    " \
                                                 "def call: (untyped out) -> void\n  end\nend\n"
                   )
    end

    it 'says how to write a tag missing its prefix' do
      assert_equal [untyped_message('rest: String', 'rest', 'Write the tag as `# @rbs *rest: String`.')],
                   untyped('def call: (*untyped rest) -> void', '@rbs rest: String')
    end

    it 'says how to write a block tag missing its `&`' do
      advice = 'Write the tag as `# @rbs &build: (String) -> void`.'

      assert_equal [untyped_message('build: (String) -> void', 'build', advice)],
                   untyped('def call: () ?{ (?) -> untyped } -> void', '@rbs build: (String) -> void')
    end

    it 'says to use the whole-method form for a name starting with `_`' do
      advice = 'rbs-inline ignores a tag whose name starts with `_`: give the method the whole-method form, ' \
               '`# @rbs (String _name) -> void`.'

      assert_equal [untyped_message('_skip: String', '_skip', advice)],
                   untyped('def call: (untyped _skip) -> void', '@rbs _skip: String')
    end

    it 'says to fix a type that is not valid RBS' do
      assert_equal [untyped_message('name: Array[', 'name', "`Array[` isn't valid RBS: fix the type.")],
                   untyped('def call: (untyped name) -> void', '@rbs name: Array[')
    end

    it 'says to fix a block type that is not valid RBS' do
      assert_equal [untyped_message('&name: (String) ->', 'name', "`(String) ->` isn't valid RBS: fix the type.")],
                   untyped('def call: () ?{ (?) -> untyped } -> void', '@rbs &name: (String) ->')
    end

    it 'says to rename a parameter whose valid optional block type rbs-inline ignored' do
      assert_equal [untyped_message('&out: ? (String) -> void', 'out', rename('out'))],
                   untyped('def call: () ?{ (?) -> untyped } -> void', '@rbs &out: ? (String) -> void')
    end
  end

  describe '.shipped_errors' do
    def shipped_errors(shipped, unshipped = '')
      Dir.mktmpdir do |dir|
        loader = RBS::EnvironmentLoader.new
        loader.add(library: 'erb')
        File.write(File.join(FileUtils.mkdir_p(File.join(dir, 'library')).first, 'library.rbs'), unshipped)
        loader.add(path: Pathname(File.join(dir, 'library')))
        generated = FileUtils.mkdir_p(File.join(dir, 'generated')).first
        File.write(File.join(generated, 'shop.rbs'), shipped)
        SigCheck.shipped_errors(loader, [generated]).map { |error| error.sub(dir, '') }
      end
    end

    it 'passes a type from a library the loader brings' do
      assert_empty shipped_errors("class Shop\n  def render: (ERB template) -> String\nend\n")
    end

    it 'flags a type nothing it loads declares' do
      assert_equal ['/generated/shop.rbs:2:13...2:21: Could not find ::Secret'],
                   shipped_errors("class Shop\n  def open: (::Secret secret) -> void\nend\n")
    end

    it 'flags a superclass nothing it loads declares' do
      assert_equal ['/generated/shop.rbs:1:0...2:3: Could not find super class: ::Secret'],
                   shipped_errors("class Shop < ::Secret\nend\n")
    end

    it 'leaves out an error inside a signature it loads but does not ship' do
      assert_empty shipped_errors("class Shop\nend\n", "class Library\n  def log: () -> ::Missing\nend\n")
    end
  end
end
