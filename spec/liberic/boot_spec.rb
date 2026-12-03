require "open3"
require "rbconfig"
require "tmpdir"

RSpec.describe "ERiC home configuration" do
  let(:root) { File.expand_path("../..", __dir__) }

  def run_ruby(env, script)
    Open3.capture3(env, RbConfig.ruby, "-I#{File.join(root, "lib")}", "-e", script, chdir: root)
  end

  it "prefers ERIC_HOME over ERIC_HOME_40" do
    stdout, stderr, status = run_ruby(
      { "ERIC_HOME" => "/preferred", "ERIC_HOME_40" => "/legacy" },
      "require 'liberic/boot'; print Liberic.eric_home"
    )

    expect(status).to be_success, stderr
    expect(stdout).to eq("/preferred")
  end

  it "falls back to ERIC_HOME_40" do
    stdout, stderr, status = run_ruby(
      { "ERIC_HOME" => nil, "ERIC_HOME_40" => "/legacy" },
      "require 'liberic/boot'; print Liberic.eric_home"
    )

    expect(status).to be_success, stderr
    expect(stdout).to eq("/legacy")
  end

  it "loads liberic/core without ERIC_HOME and without loading ERiC" do
    stdout, stderr, status = run_ruby(
      { "ERIC_HOME" => nil, "ERIC_HOME_40" => nil },
      <<~RUBY
        require 'liberic/core'
        print Liberic.booted?, ' '
        begin
          Liberic::SDK::API
        rescue Liberic::InitializationError => error
          print error.message
        end
      RUBY
    )

    expect(status).to be_success, stderr
    expect(stdout).to eq("false ERiC is not loaded yet; call Liberic.boot! first")
  end

  it "raises InitializationError on require 'liberic' without ERIC_HOME" do
    _, stderr, status = run_ruby({ "ERIC_HOME" => nil, "ERIC_HOME_40" => nil }, "require 'liberic'")

    expect(status).not_to be_success
    expect(stderr).to include("Liberic::InitializationError", "ERIC_HOME or ERIC_HOME_40 environment variable not found")
  end

  context "with the installed ERiC SDK" do
    before { skip "install ERiC with `bundle exec rake eric:install`" unless EricSdk.installed? }

    it "boots explicitly with a log directory and only once" do
      Dir.mktmpdir("liberic-log") do |log_path|
        stdout, stderr, status = run_ruby(
          { "ERIC_HOME" => nil, "ERIC_HOME_40" => nil },
          <<~RUBY
            require 'liberic/core'
            Liberic.boot!(eric_home: #{EricSdk.home.inspect}, log_path: #{log_path.inspect})
            require 'liberic'
            print Liberic.booted?, ' ', Liberic::ERIC_HOME == Liberic.eric_home, ' ', Liberic.log_path
            begin
              Liberic.boot!
            rescue Liberic::InitializationError => error
              print ' ', error.message
            end
          RUBY
        )

        expect(status).to be_success, stderr
        expect(stdout).to eq("true true #{log_path} ERiC has already been initialized")
        expect(File).to exist(File.join(log_path, "eric.log"))
      end
    end

    it "boots on require 'liberic' with ERIC_HOME" do
      stdout, stderr, status = run_ruby(
        { "ERIC_HOME" => EricSdk.home, "ERIC_HOME_40" => nil },
        "require 'liberic'; print Liberic.booted?"
      )

      expect(status).to be_success, stderr
      expect(stdout).to eq("true")
    end
  end
end
