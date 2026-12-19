# frozen_string_literal: true

module Riffer::Rig::SDK
  extend self

  CONFIRM_QUESTION = 'Install the %s gem now?' #: String

  PROGRESS_LABEL = 'Installing %s %s' #: String

  BUNDLER_MESSAGE = "%s is not installed and Bundler manages the load path; add gem '%s', '%s' to the Gemfile" #: String

  DECLINED_MESSAGE = "%s is not installed; install it with gem install %s -v '%s' or add it to a Gemfile" #: String

  INSTALL_FAILED_MESSAGE = '%s could not be installed: %s' #: String

  FAILED_MESSAGE = '%s was installed but could not be loaded' #: String

  private_constant :CONFIRM_QUESTION,
                   :PROGRESS_LABEL,
                   :BUNDLER_MESSAGE,
                   :DECLINED_MESSAGE,
                   :INSTALL_FAILED_MESSAGE,
                   :FAILED_MESSAGE

  # @rbs gem: String
  # @rbs requirement: String
  # @rbs host: Riffer::Rig::Hosts::_Host
  # @rbs installer: singleton(Gem)
  # @rbs specs: singleton(Gem::Specification)
  # @rbs bundled: bool
  # @rbs return: String?
  def ensure(gem, requirement, host:, installer: Gem, specs: Gem::Specification, bundled: !defined?(Bundler).nil?)
    return nil if installed?(gem, requirement, specs) && require_gem(gem)
    return format(BUNDLER_MESSAGE, gem, gem, requirement) if bundled

    confirmed = host.capabilities.include?(:confirm) && host.confirm?(format(CONFIRM_QUESTION, gem))
    return format(DECLINED_MESSAGE, gem, gem, requirement) unless confirmed

    failure = install(gem, requirement, host: host, installer: installer)
    return failure if failure
    return nil if require_gem(gem)

    format(FAILED_MESSAGE, gem)
  end

  private

  # @rbs gem: String
  # @rbs requirement: String
  # @rbs host: Riffer::Rig::Hosts::_Host
  # @rbs installer: singleton(Gem)
  # @rbs return: String?
  def install(gem, requirement, host:, installer:)
    host.progress(format(PROGRESS_LABEL, gem, requirement)) do
      installer.install(gem, Gem::Requirement.new(requirement))
      installer.clear_paths
    end
    nil
  rescue Gem::Exception => e
    format(INSTALL_FAILED_MESSAGE, gem, e.message)
  end

  # @rbs gem: String
  # @rbs requirement: String
  # @rbs specs: singleton(Gem::Specification)
  # @rbs return: bool
  def installed?(gem, requirement, specs)
    specs.find_by_name(gem, requirement)
    true
  rescue Gem::LoadError
    false
  end

  # @rbs gem: String
  # @rbs return: bool
  def require_gem(gem)
    require gem
    true
  rescue ::LoadError
    false
  end
end
