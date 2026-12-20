# frozen_string_literal: true

require 'bearings/rake'
require 'fileutils'
require 'rake/testtask'
require 'rbconfig'
require 'rubocop/rake_task'
require 'tmpdir'

GEMSPEC = 'riffer-rig.gemspec'

Bearings::Rake.install

requested_tests = ENV.delete('TEST')&.split(',')
whole_suite = requested_tests.nil? && !ENV.key?('TESTOPTS')

Rake::TestTask.new(:test) do |t|
  t.libs << 'test' << 'lib'
  t.test_files = FileList[*(requested_tests || 'test/**/*_test.rb')]
  t.ruby_opts << '-rsupport/coverage' if whole_suite
  t.warning = false
end

RuboCop::RakeTask.new(:lint) do |t|
  t.options = ['--ignore-parent-exclusion', *ENV.fetch('RUBOCOP_OPTS', '').split]
end

desc 'Install the gem signatures rbs_collection.lock.yaml locks, writing the lockfile if there is none'
task :setup do
  sh 'rbs collection install'
end

def write_signatures(output)
  FileUtils.rm_rf(output)
  FileUtils.mkdir_p(output)
  sh 'rbs-inline', '--opt-out', "--output=#{output}", 'lib', verbose: false
end

def check_current(committed, prefix)
  FileUtils.mkdir_p('tmp')
  Dir.mktmpdir(prefix, 'tmp') do |dir|
    fresh = File.join(dir, File.basename(committed))
    yield fresh
    sh 'diff', '-ru', committed, fresh do |ok, _|
      abort "#{committed} is out of date; run bin/generate and commit the result" unless ok
    end
  end
end

PUBLIC_API = 'docs/PUBLIC_API.md'

def public_api_entries
  require 'yaml'
  require_relative 'rakelib/public_api'
  PublicApi.entries(YAML.safe_load_file('public_api.yml'))
end

def write_public_api(output, entries)
  env = PublicApi.environment(%w[sig/generated sig/manual], PublicApi.loader(libraries: %w[riffer]))
  errors = PublicApi.errors(entries, env)
  abort errors.join("\n") unless errors.empty?
  File.write(output, PublicApi.render(entries, env))
end

desc "Regenerate sig/generated from the inline annotations in lib/, then #{PUBLIC_API} from public_api.yml"
task :generate do
  write_signatures('sig/generated')
  write_public_api(PUBLIC_API, public_api_entries)
end

namespace :generate do
  desc 'Regenerate sig/generated whenever a file in lib/ changes'
  task :watch do
    require 'guard'
    require 'guard/commander'

    Guard.start(no_interactions: true)
  end
end

def signature_files(pattern)
  Dir[pattern].to_h { |path| [path, File.read(path)] }
end

namespace :rbs do
  desc 'Fail if sig/generated is out of date with lib/'
  task :check do
    FileUtils.mkdir_p('sig/generated')
    check_current('sig/generated', 'rbs-check') { |fresh| write_signatures(fresh) }
  end

  desc 'Fail if rbs_collection.lock.yaml is out of date with rbs_collection.yaml or Gemfile.lock'
  task :collection_check do
    before = File.read('rbs_collection.lock.yaml')
    sh 'rbs collection update', verbose: false
    next if File.read('rbs_collection.lock.yaml') == before

    File.write('rbs_collection.lock.yaml', before)
    abort 'rbs_collection.lock.yaml is out of date; run `bundle exec rbs collection update` and commit the result'
  end

  desc 'Fail if a sig/manual file has no lib/ counterpart (a file or a Zeitwerk namespace directory)'
  task :lint_manual do
    stale = Dir['sig/manual/**/*.rbs'].reject do |file|
      lib_path = file.sub('sig/manual/', 'lib/').delete_suffix('.rbs')
      File.exist?("#{lib_path}.rb") || Dir.exist?(lib_path)
    end
    abort "sig/manual files without a lib/ counterpart: #{stale.join(', ')}" unless stale.empty?
  end

  desc 'Fail if a class sig/ declares `< Data` is declared again anywhere in sig/'
  task :lint_data do
    require_relative 'rakelib/sig_check'

    offences = SigCheck.reopened_data_classes(signature_files('sig/**/*.rbs'))
    abort offences.join("\n") unless offences.empty?
  end

  desc 'Fail if sig/generated has a parameter `untyped` although its # @rbs tag gives it a type'
  task :lint_tags do
    require_relative 'rakelib/sig_check'

    offences = SigCheck.untyped_tagged_parameters(signature_files('sig/generated/**/*.rbs'))
    abort offences.join("\n") unless offences.empty?
  end

  desc 'Fail if a signature the gem ships names a type that only sig/_private declares'
  task :validate_shipped do
    require 'steep'
    require_relative 'rakelib/sig_check'

    steepfile = Pathname('Steepfile').expand_path
    project = Steep::Project.new(steepfile_path: steepfile)
    Steep::Project::DSL.parse(project, steepfile.read, filename: steepfile.to_s)
    errors = SigCheck.shipped_errors(project.targets.fetch(0).new_env_loader, %w[sig/generated sig/manual])
    next if errors.empty?

    abort [
      *errors,
      'A project that installs the gem loads sig/generated and sig/manual, not sig/_private: declare the type ' \
      'in sig/manual, as an interface of the methods used, an empty module when a signature extends or ' \
      'includes it, or an empty class when one inherits from it'
    ].join("\n")
  end
end

namespace :api do
  desc "Fail if #{PUBLIC_API} is out of date, or a guide names a Riffer::Rig constant public_api.yml leaves out"
  task :check do
    entries = public_api_entries
    check_current(PUBLIC_API, 'api-check') { |fresh| write_public_api(fresh, entries) }

    guides = (Dir['docs/*.md', 'README.md'] - [PUBLIC_API]).to_h { |path| [path, File.read(path)] }
    unlisted = PublicApi.unlisted(guides, entries)
    abort unlisted.join("\n") unless unlisted.empty?
  end
end

namespace :steep do
  desc 'Type-check lib/ with Steep'
  task :check do
    sh "steep check --no-daemon #{ENV.fetch('STEEP_OPTS', '')}".strip
  end
end

desc 'Check the signatures, the public API document and the RBS collection are current, lint them, then type-check'
task typecheck: %w[
  rbs:check api:check rbs:collection_check rbs:lint_manual rbs:lint_data rbs:lint_tags rbs:validate_shipped steep:check
]

namespace :gemspec do
  desc 'Fail if the gemspec depends on a provider SDK at runtime'
  task :check do
    sdks = Gem::Specification.load(GEMSPEC).runtime_dependencies.map(&:name) &
           %w[anthropic openai aws-sdk-bedrockruntime]
    abort "#{GEMSPEC} depends on a provider SDK: #{sdks.join(', ')}" unless sdks.empty?
  end
end

desc 'Build the gem into pkg/, then install it into an empty GEM_HOME and check it loads'
task build: 'gemspec:check' do
  spec = Gem::Specification.load(GEMSPEC)
  missing = Dir['lib/**/*.rb', 'sig/**/*.rbs'] - spec.files
  abort "#{GEMSPEC} leaves out #{missing.join(', ')}" unless missing.empty?

  gem_file = File.join('pkg', spec.file_name)
  FileUtils.mkdir_p(%w[pkg tmp])
  sh 'gem', 'build', GEMSPEC, '--output', gem_file

  Dir.mktmpdir('install', 'tmp') do |dir|
    gem_home = File.expand_path(dir)
    gem_path_with_bundled_dependencies = [gem_home, *Gem.path].join(File::PATH_SEPARATOR)
    env = { 'GEM_HOME' => gem_home, 'GEM_PATH' => gem_path_with_bundled_dependencies }
    load_every_shipped_file = <<~RUBY
      require 'riffer/rig'
      spec = Gem.loaded_specs.fetch('riffer-rig')
      abort "loaded \#{spec.full_gem_path}, not the built gem" unless spec.full_gem_path.start_with?(ENV['GEM_HOME'])
      Zeitwerk::Loader.eager_load_all
      puts "loaded riffer-rig \#{Riffer::Rig::VERSION} from the built gem"
    RUBY
    Bundler.with_unbundled_env do
      sh env, 'gem', 'install', '--local', '--no-document', gem_file
      sh env, RbConfig.ruby, '-e', load_every_shipped_file, verbose: false
    end
  end
end
