# frozen_string_literal: true

D = Steep::Diagnostic

if RBS::Environment::ModuleEntry.instance_method(:validate_type_params).owner == RBS::Environment::ModuleEntry
  validate_once = Module.new do
    def validate_type_params
      return if @validated_decl_count == context_decls.size

      super
      @validated_decl_count = context_decls.size
    end
  end
  RBS::Environment::ModuleEntry.prepend(validate_once)
  RBS::Environment::ClassEntry.prepend(validate_once)
end

target :lib do
  signature 'sig/generated'
  signature 'sig/manual'
  signature 'sig/_private'

  check 'lib'

  collection_config 'rbs_collection.yaml'

  library 'date'
  library 'securerandom'
  library 'json'
  library 'open3'
  library 'io-console'
  library 'optparse'
  library 'tmpdir'
  library 'time'

  configure_code_diagnostics(D::Ruby.all_error)
end
