require "open3"
require "rbconfig"
require "liberic/core"

# Reads (and writes back) every Liberic::Config accessor against the installed
# ERiC SDK, so renamed or removed settings show up after an SDK upgrade.
RSpec.describe "Liberic::Config with the installed ERiC SDK" do
  before { EricSdk.require!(self) }

  let(:config) { Liberic.config }

  Liberic::Config::SETTINGS.each do |name, accessor|
    it "reads and writes #{accessor} (#{name})" do
      value = config.public_send(accessor)
      config.public_send("#{accessor}=", value)
      expect(config.public_send(accessor)).to eq(value)
    ensure
      Liberic::SDK::API.einstellung_zuruecksetzen(name) if Liberic.booted?
    end
  end

  Liberic::Config::UNSUPPORTED_SETTINGS.each_key do |accessor|
    it "raises UnsupportedSettingError for #{accessor}" do
      expect { config.public_send(accessor) }.to raise_error(Liberic::Config::UnsupportedSettingError)
    end
  end

  it "still raises an ERiC error for unknown setting names" do
    expect { config["basis.home_dir"] }.to raise_error(Liberic::Helpers::Invocation::Error) { |error|
      expect(error.error).to eq("ERIC_GLOBAL_EINSTELLUNG_NAME_UNGUELTIG")
    }
  end
end

RSpec.describe "Liberic::Config log callback" do
  before { skip "install ERiC with `bundle exec rake eric:install`" unless EricSdk.installed? }

  it "survives garbage collection while ERiC keeps logging" do
    script = <<~RUBY
      require "liberic"
      Liberic.config.detailed_logs = true
      10.times do
        50_000.times { Object.new }
        GC.start(full_mark: true, immediate_sweep: true)
        GC.compact if GC.respond_to?(:compact)
        Liberic::Helpers::Invocation.with_result_buffer { |handle| Liberic::SDK::API.version(handle) }
      end
      print "ok"
    RUBY
    stdout, stderr, status = Open3.capture3(
      { "ERIC_HOME" => EricSdk.home, "ERIC_HOME_40" => nil },
      RbConfig.ruby, "-I#{File.join(EricSdk::ROOT, "lib")}", "-e", script
    )

    expect(status).to be_success, stderr.lines.first(5).join
    expect(stdout).to eq("ok")
  end
end
