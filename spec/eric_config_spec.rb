require "tmpdir"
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

  # Runs +body+ in a new process, booted with a temporary log_path. +activity+
  # calls ERiC and returns the size of eric.log; LOGGER counts the messages.
  def run_with_log_path(body)
    script = <<~SCRIPT
      require "liberic/core"
      Liberic.boot!(log_path: ARGV[0])
      LOG = File.join(ARGV[0], "eric.log")
      def activity
        3.times { Liberic::Helpers::Invocation.with_result_buffer { |handle| Liberic::SDK::API.version(handle) } }
        File.size(LOG)
      end
      LOGGER = Object.new
      def LOGGER.messages = (@messages ||= [])
      def LOGGER.add(*args) = messages << args
      #{body}
    SCRIPT
    Dir.mktmpdir("liberic-log") do |log_path|
      stdout, stderr, status = Open3.capture3(
        { "ERIC_HOME" => EricSdk.home, "ERIC_HOME_40" => nil },
        RbConfig.ruby, "-I#{File.join(EricSdk::ROOT, "lib")}", "-e", script, log_path
      )
      expect(status).to be_success, stderr.lines.first(5).join
      stdout.split.map(&:to_i)
    end
  end

  # Documents the behavior described in the README (measured with ERiC
  # 43.5.4.0): registering the callback with schreibeEricLogDatei=0 stops
  # eric.log in the log_path passed to Liberic.boot!.
  it "stops eric.log once Liberic.config is used, and passes the messages to the logger" do
    before, after_activity, with_config, after_more_activity, messages = run_with_log_path(<<~BODY)
      sizes = [File.size(LOG), activity]
      Liberic.config.logger = LOGGER
      sizes += [File.size(LOG), activity]
      print [*sizes, LOGGER.messages.size].join(" ")
    BODY

    expect(after_activity).to be > before
    expect(after_more_activity).to eq(with_config)
    expect(messages).to be > 0
  end

  it "keeps eric.log with log_file = true, also with a logger, and stops it with log_file = false" do
    before, after_activity, messages, stopped, after_more_activity, log_file = run_with_log_path(<<~BODY)
      Liberic.config.log_file = true
      Liberic.config.logger = LOGGER
      sizes = [File.size(LOG), activity, LOGGER.messages.size]
      Liberic.config.log_file = false
      sizes += [File.size(LOG), activity]
      print [*sizes, Liberic.config.log_file ? 1 : 0].join(" ")
    BODY

    expect(after_activity).to be > before
    expect(messages).to be > 0
    expect(after_more_activity).to eq(stopped)
    expect(log_file).to eq(0)
  end
end
