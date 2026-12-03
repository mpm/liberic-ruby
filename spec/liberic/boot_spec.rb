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

    it "recovers from a failed library load without keeping the invalid home" do
      Dir.mktmpdir("liberic-retry") do |directory|
        stdout, stderr, status = run_ruby(
          { "ERIC_HOME" => nil, "ERIC_HOME_40" => nil },
          <<~RUBY
            require 'liberic/core'
            begin
              Liberic.boot!(eric_home: #{File.join(directory, 'missing-sdk').inspect})
            rescue LoadError
              abort 'failed load kept the SDK home' unless Liberic.eric_home.nil?
              abort 'failed load defined ERIC_HOME' if Liberic.const_defined?(:ERIC_HOME, false)
              abort 'failed load defined ERIC_LIB_FOLDER' if Liberic.const_defined?(:ERIC_LIB_FOLDER, false)
            end
            Liberic.boot!(eric_home: #{EricSdk.home.inspect}, log_path: #{directory.inspect})
            print Liberic.booted?, ' ', Liberic::ERIC_HOME == Liberic.eric_home,
              ' ', Liberic::ERIC_LIB_FOLDER == Liberic.library_folder
          RUBY
        )

        expect(status).to be_success, stderr
        expect(stdout).to eq("true true true")
      end
    end

    it "rejects changing the loaded SDK after initialization fails and allows retrying it" do
      Dir.mktmpdir("liberic-retry") do |directory|
        stdout, stderr, status = run_ruby(
          { "ERIC_HOME" => nil, "ERIC_HOME_40" => nil },
          <<~RUBY
            require 'liberic/core'
            home = #{EricSdk.home.inspect}
            begin
              Liberic.boot!(eric_home: home, log_path: #{File.join(directory, 'missing-log-directory').inspect})
            rescue Liberic::InitializationError => error
              abort error.message unless error.message.include?('EricInitialisiere failed')
              puts 'initialization failed'
            end
            abort 'failed initialization marked ERiC booted' if Liberic.booted?
            abort 'failed initialization committed the log path' unless Liberic.log_path.nil?
            begin
              Liberic.boot!(eric_home: #{File.join(directory, 'another-sdk').inspect}, log_path: #{directory.inspect})
            rescue Liberic::InitializationError => error
              abort error.message unless error.message.include?('cannot change eric_home')
              puts 'SDK change rejected'
            end
            abort 'SDK change replaced the home' unless Liberic.eric_home == File.expand_path(home)
            Liberic.boot!(eric_home: home, log_path: #{directory.inspect})
            print Liberic.booted?, ' ', Liberic::ERIC_HOME == Liberic.eric_home,
              ' ', Liberic::ERIC_LIB_FOLDER == Liberic.library_folder, ' ', Liberic.log_path
          RUBY
        )

        expect(status).to be_success, stderr
        expect(stdout).to eq("initialization failed\nSDK change rejected\ntrue true true #{directory}")
        expect(File).to exist(File.join(directory, "eric.log"))
      end
    end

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
