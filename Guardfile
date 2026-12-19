# frozen_string_literal: true

guard :shell do
  watch(%r{^(lib/.*\.rb|sig/manual/.*\.rbs|public_api\.yml)$}) do
    system('bin/generate')
  end
end
