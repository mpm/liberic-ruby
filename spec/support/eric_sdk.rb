require "liberic/sdk/configuration"

# Locates the installed ERiC SDK and boots Liberic against it, in the spec
# process. Specs that need ERiC call `EricSdk.require!` (skips without SDK);
# specs that call EricBearbeiteVorgang also call `EricSdk.hersteller_id!`.
module EricSdk
  ROOT = File.expand_path("../..", __dir__)

  module_function

  def version
    Liberic::SDK::Configuration::LIBERICAPI_VERSION.last
  end

  def home
    ENV["ERIC_HOME"] || File.join(ROOT, ".eric", "ERiC-#{version}", "Linux-x86_64")
  end

  def installed?
    File.file?(File.join(home, "lib", "libericapi.so"))
  end

  def example_filing
    File.join(home, "Beispiel", "ericdemo-java", "ESt_2020.xml")
  end

  # ERiC 43 rejects the SDK's test manufacturer ID 74931 for test cases as
  # well, so processing specs need a real one. It is read from the
  # environment and must never be written to the repository.
  def hersteller_id
    id = ENV["ERIC_HERSTELLER_ID"].to_s.strip
    id.empty? ? nil : id
  end

  def require!(example)
    example.skip("install ERiC #{version} with `bundle exec rake eric:install`") unless installed?

    require "liberic/core"
    Liberic.boot!(eric_home: home) unless Liberic.booted?
  end

  def hersteller_id!(example)
    hersteller_id || example.skip("set ERIC_HERSTELLER_ID to your ELSTER manufacturer ID to run EricBearbeiteVorgang specs")
  end

  # The software certificate of the SDK examples (PIN 123456).
  def test_certificate
    File.join(home, "Beispiel", "ericdemo-java", "test-softidnr-pse.pfx")
  end

  # Specs that send test cases to ELSTER need network access and run only
  # with ERIC_SEND_SPECS=1.
  def send_specs!(example)
    example.skip("set ERIC_SEND_SPECS=1 to send test cases to ELSTER") unless ENV["ERIC_SEND_SPECS"] == "1"
  end
end
