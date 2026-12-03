module Liberic
  class InitializationError < StandardError
  end

  extend self

  # Loads the ERiC library and initializes it (+EricInitialisiere()+).
  #
  # <tt>require "liberic"</tt> calls this with the defaults. To control when
  # and how ERiC is initialized, require <tt>"liberic/core"</tt> instead (for
  # example with <tt>gem "liberic", require: "liberic/core"</tt>) and call
  # +boot!+ yourself:
  #
  #   Liberic.boot!(eric_home: "/opt/ERiC-43.5.4.0/Linux-x86_64", log_path: "log/eric")
  #
  # +eric_home+ the SDK directory containing +lib/libericapi.so+ (default: ERIC_HOME, then ERIC_HOME_40)
  # +plugin_path+ the directory searched for ERiC plugins (default: ERiC's library directory)
  # +log_path+ the directory for +eric.log+ (default: the system's temporary directory).
  #            ERiC cannot change it after initialization. ERiC stops writing
  #            +eric.log+ once +Liberic.config+ is first used, unless
  #            <tt>Liberic.config.log_file = true</tt>; see +Config#log_file=+.
  #
  # ERiC is initialized once per process; calling +boot!+ again raises
  # +InitializationError+. ERiC's single-threading API is not thread safe.
  # If initialization fails after loading the library, a retry must use the
  # same +eric_home+: the native API is already bound to that SDK.
  def boot!(eric_home: nil, plugin_path: nil, log_path: nil)
    raise InitializationError.new('ERiC has already been initialized') if booted?

    home = eric_home || ENV['ERIC_HOME'] || ENV['ERIC_HOME_40'] || raise(
      InitializationError.new(
        'ERIC_HOME or ERIC_HOME_40 environment variable not found ' \
        '(set it to the ERiC SDK directory, or run `bundle exec rake eric:install`)'
      )
    )
    home = File.expand_path(home)
    if @loaded_eric_home && @loaded_eric_home != home
      raise InitializationError.new("ERiC is already loaded from #{@loaded_eric_home}; cannot change eric_home to #{home} in this process")
    end
    plugin_path = plugin_path && File.expand_path(plugin_path)
    log_path = log_path && File.expand_path(log_path)

    previous_home = @eric_home
    @eric_home = home # SDK::API uses library_path while loading.
    begin
      require 'liberic/sdk/api'
    rescue LoadError, StandardError
      @eric_home = previous_home
      raise
    end
    @loaded_eric_home = home

    code = SDK::API.initialisiere(plugin_path, log_path)
    unless code == SDK::Fehlercodes::ERIC_OK
      raise InitializationError.new("EricInitialisiere failed: #{Helpers::Invocation.error_name(code)} (#{code})")
    end
    @plugin_path = plugin_path
    @log_path = log_path
    define_home_constants
    @booted = true

    check_eric_version!
    true
  end

  def booted?
    @booted == true
  end

  def eric_home
    @eric_home || ENV['ERIC_HOME'] || ENV['ERIC_HOME_40']
  end

  # The directory passed to +boot!+ as +log_path+, or +nil+ if ERiC writes
  # +eric.log+ to the system's temporary directory.
  attr_reader :log_path

  # The directory passed to +boot!+ as +plugin_path+, or +nil+ for ERiC's default.
  attr_reader :plugin_path

  def library_folder
    File.expand_path('lib', eric_home)
  end

  def library_path
    suffix = if RUBY_PLATFORM =~ /linux/
      'so'
    elsif RUBY_PLATFORM =~ /darwin/
      'dylib'
    else
      'dll'
    end
    File.expand_path("libericapi.#{suffix}", library_folder)
  end

  def check_eric_version!
    version_response = Response::Version.new(
      Helpers::Invocation.with_result_buffer do |handle|
        SDK::API::version(handle)
      end
    )

    eric_version = version_response.for_library('libericapi')
    if !SDK::Configuration::LIBERICAPI_VERSION.include?(eric_version)
      #raise InitializationError.new("ERiC #{SDK::Configuration::LIBERICAPI_VERSION.join(', ')} required, but #{eric_version} found.")
      warn "ERiC #{SDK::Configuration::LIBERICAPI_VERSION.join(', ')} required, but #{eric_version} found."
    end
  end

  private

  # ERIC_HOME and ERIC_LIB_FOLDER were defined when the gem was required in
  # earlier versions; keep them for applications that use them.
  def define_home_constants
    const_set(:ERIC_HOME, @eric_home) unless const_defined?(:ERIC_HOME, false)
    const_set(:ERIC_LIB_FOLDER, library_folder) unless const_defined?(:ERIC_LIB_FOLDER, false)
  end
end
