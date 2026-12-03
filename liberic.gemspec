# coding: utf-8
lib = File.expand_path('../lib', __FILE__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require 'liberic/version'

Gem::Specification.new do |spec|
  spec.name          = "liberic"
  spec.version       = Liberic::VERSION
  spec.authors       = ["Malte Münchert"]
  spec.license       = 'MIT'
  spec.email         = ["malte.muenchert@gmx.net"]

  spec.summary       = %q{Ruby bindings for ERiC, the ELSTER library for German tax filings}
  spec.description   = %q{Liberic is a Ruby wrapper for ERiC (ELSTER Rich Client), the native library for validating, printing and submitting tax filings to Germany's tax authorities through ELSTER. The ERiC SDK is not included; a Rake task installs it on Linux x86-64.}
  spec.homepage      = "https://github.com/mpm/liberic-ruby"

  spec.metadata = {
    "homepage_uri"      => spec.homepage,
    "changelog_uri"     => "#{spec.homepage}/blob/master/CHANGELOG.md",
    "documentation_uri" => "https://www.rubydoc.info/github/mpm/liberic-ruby",
    "bug_tracker_uri"   => "#{spec.homepage}/issues"
  }

  # Package the library and user documentation only, not the repository's
  # development, CI and container files.
  spec.files         = `git ls-files -z`.split("\x0").select do |f|
    f.start_with?("lib/", "examples/") || %w[README.md CHANGELOG.md LICENSE].include?(f)
  end
  spec.bindir        = "exe"
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]
  spec.required_ruby_version = ">= 3.3"

  spec.add_dependency "ffi", "~> 1.16"
  # A default gem up to Ruby 3.4 and a bundled gem since Ruby 4.0, which
  # Bundler only loads when it is declared.
  spec.add_dependency "logger", "~> 1.6"
  spec.add_dependency "nokogiri", "~> 1.16"

  spec.add_development_dependency "rake", "~> 13.1"
  spec.add_development_dependency "rspec", "~> 3.13"
  spec.add_development_dependency "rubyzip", ">= 3.4"
end
