require 'liberic/helpers'

module Liberic

  # Provides an interface to ERiC's configuration parameters and logging.
  #
  # == Scope
  #
  # This class is not meant to be instantiated directly. An instance is created
  # the first time it is accessed in the Liberic namespace.
  #
  #   Liberic.config # will return an instance of Config
  #
  # == Configuration parameters
  #
  # Configuration parameters can be accessed with the hash notation.
  # Keys are passed to ERiC directly, so they must be in German (see ERiC
  # documentation for this).
  #
  # Example:
  #
  #   Liberic.config['validieren.fehler_max'] # 30
  #
  # +Config+ provides an english abstraction to these parameters with +attr_accessor+
  # like getter/setter methods:
  #
  #   Liberic.config.validation_error_limit = 30
  #
  # The settings available as accessors are (German names in parenthesis):
  #
  # * +allow_test_id+ (basis.test_id_erlaubt) allow test tax ids (Test-Steueridentifikationsnummern)
  # * +detailed_logs+ (log.detailed) set log level to debug. Also disables rolling logs (if +detailed_logs+ is +false+, ERiC will create a maximum of ten log files on disk, each with 1 MB of size. The oldest file will be deleted when rolling over). *WARNING*: Logging to disk is disabled after instantiating +Config+, unless +log_file+ is +true+. See +logger=+ and +log_file=+.
  # * +connect_timeout+ (transfer.connect_timeout) maximum time in seconds to wait for a connection, 0 for no limit
  # * +response_timeout+ (transfer.response_timeout) maximum time in seconds to wait for a response, 0 for no limit
  # * +validation_error_limit+ (validieren.fehler_max) limits the amount of errors that are returned when processing or checking tax filings. This means even though 50 fields inside the tax report are missing, only the first 30 are reported as part of the response.
  # * +validation_hint_limit+ (validieren.hinweise_max) limits the amount of hints in the same way
  # * +network+ (transfer.netz) the network of the ELSTER servers: empty for the public internet, "ndb" for the Netz des Bundes
  # * +test_date+ (test.datum) date and time (JJJJMMTThhmmss) used as the current time when checking test cases
  # * +proxy_host+, +proxy_port+, +proxy_username+, +proxy_password+, +proxy_auth+ (http.proxy_*) proxy configuration
  #
  # The following accessors refer to settings that ERiC 43 no longer has.
  # They raise +UnsupportedSettingError+ with a hint to the replacement:
  #
  # * +eric_home+ (basis.home_dir): use +Liberic.eric_home+
  # * +log_path+ (basis.log_dir): pass +log_path:+ to +Liberic.boot!+; read it with +Liberic.log_path+
  # * +data_path+ (basis.data_dir): pass +:filename+ to +Process#execute+ (ERiC has no default PDF directory)
  # * +online+ (transfer.netz.doi): use +network+
  #
  class Config
    attr_reader :logger

    # +true+ if ERiC keeps writing +eric.log+, see +log_file=+.
    attr_reader :log_file

    def initialize
      @log_file = false
      install_logger
    end

    # Set to +true+ to keep ERiC writing +eric.log+ (to the +log_path+ passed
    # to +Liberic.boot!+) while the log callback is registered, so that its
    # messages go to the file as well as to +logger+. Defaults to +false+:
    # ERiC stops writing +eric.log+ when +Config+ is created. Set it right
    # after +Liberic.boot!+:
    #
    #    Liberic.config.log_file = true
    #
    def log_file=(log_file)
      log_file = log_file ? true : false
      register_log_callback(log_file)
      @log_file = log_file
    end

    # Assign an instance of Logger that will be called whenever ERiC creates
    # log output.
    #
    # *WARNING*: +Config+ registers its log callback when it is created, that
    # is the first time +Liberic.config+ is used, also just to read or change
    # a setting. From then on ERiC no longer writes +eric.log+ (to the
    # +log_path+ passed to +Liberic.boot!+) for the rest of the process, and
    # its log messages are discarded until a logger is assigned (measured with
    # ERiC 43.5.4.0). Set +log_file+ to +true+ to keep +eric.log+.
    #
    # ==== Attributes
    #
    # * +logger+ - A Ruby Logger instance or nil
    #
    # ==== Examples
    #
    # An instance of +Config+ is provided in the +Liberic+ namespace. A logger
    # can be assigned like this:
    #
    #    Liberic.config.logger = Logger.new(STDOUT)
    #    Liberic.config.logger.level = Logger::WARN
    #
    # ERiC does not send debug log messages by default. To do this, change ERiC's
    # configuration:
    #
    #    Liberic.config.detailed_logs = true
    #
    # and make sure +:level:+ of your +Logger+ is not filtering debug messages.
    #
    def logger=(logger)
      @logger = logger
    end

    # ERiC settings available as accessors, see the ERiC developer handbook,
    # chapter "Bedeutung der ERiC-Einstellungen".
    SETTINGS = {
      'basis.test_id_erlaubt'     => :allow_test_id,
      'log.detailed'              => :detailed_logs,
      'transfer.connect_timeout'  => :connect_timeout,
      'transfer.response_timeout' => :response_timeout,
      'validieren.fehler_max'     => :validation_error_limit,
      'validieren.hinweise_max'   => :validation_hint_limit,
      'transfer.netz'             => :network,
      'test.datum'                => :test_date,
      'http.proxy_host'           => :proxy_host,
      'http.proxy_port'           => :proxy_port,
      'http.proxy_username'       => :proxy_username,
      'http.proxy_password'       => :proxy_password,
      'http.proxy_auth'           => :proxy_auth
    }.freeze

    # Accessors of settings that ERiC no longer supports, with the replacement.
    UNSUPPORTED_SETTINGS = {
      eric_home: 'basis.home_dir is not an ERiC setting anymore; use Liberic.eric_home',
      log_path:  'basis.log_dir is not an ERiC setting anymore; pass log_path: to Liberic.boot! ' \
                 '(read it with Liberic.log_path)',
      data_path: 'basis.data_dir is not an ERiC setting anymore; pass :filename to Liberic::Process#execute',
      online:    'transfer.netz.doi is not an ERiC setting anymore; use Liberic.config.network ' \
                 '(transfer.netz, "ndb" for the Netz des Bundes)'
    }.freeze

    # Raised by accessors of settings that ERiC no longer supports. It is a
    # +Helpers::Invocation::Error+, which these accessors raised before.
    class UnsupportedSettingError < Helpers::Invocation::Error
    end

    SETTINGS.each do |setting_in_eric, setting_in_ruby|
      define_method setting_in_ruby do
        send(:[], setting_in_eric)
      end

      define_method "#{setting_in_ruby}=" do |value|
        send(:[]=, setting_in_eric, value)
      end
    end

    UNSUPPORTED_SETTINGS.each do |setting_in_ruby, message|
      define_method(setting_in_ruby) { raise UnsupportedSettingError.new(message) }
      define_method("#{setting_in_ruby}=") { |_value| raise UnsupportedSettingError.new(message) }
    end

    def [](key)
      convert_to_ruby(
        Helpers::Invocation.with_result_buffer do |handle|
          SDK::API.einstellung_lesen(key, handle)
        end
      )
    end

    def []=(key, value)
      Helpers::Invocation.raise_on_error(
        SDK::API.einstellung_setzen(
          key,
          convert_to_eric(value)
        )
      )
    end

    private

    def install_logger
      # ERiC keeps calling the callback after registration. Keep a reference,
      # otherwise the GC frees the FFI::Function and ERiC jumps into freed memory.
      @log_callback = SDK::API.generate_log_callback do |category, level, message|
        if @logger.respond_to?(:add)
          @logger.add(SDK::Types::LOGGER_SEVERITY[level], message, category)
        end
      end
      register_log_callback(@log_file)
    end

    # Registers the callback (again). The second argument of
    # EricRegistriereLogCallback, schreibeEricLogDatei, is 0 to stop ERiC from
    # writing eric.log and 1 to write it as well. In ERiC 43.5.4.0 it alone
    # decides about eric.log, also when deregistering with NULL.
    def register_log_callback(log_file)
      Helpers::Invocation.raise_on_error(
        SDK::API.registriere_log_callback(@log_callback, log_file ? 1 : 0, nil)
      )
    end

    def convert_to_ruby(value)
      if value.to_i.to_s == value
        value.to_i
      elsif ['ja', 'yes'].include?(value.downcase)
        true
      elsif ['nein', 'no'].include?(value.downcase)
        false
      else
        value.force_encoding(SDK::Configuration::ENCODING).encode(Encoding::default_external)
      end
    end

    def convert_to_eric(value)
      if [true, false].include?(value)
        value ? 'ja' : 'nein'
      else
        value
      end.to_s.encode(SDK::Configuration::ENCODING)
    end

    def get(key)
      Helpers::Invocation.with_result_buffer(true) do |handle|
        SDK::API.einstellung_lesen(key, handle)
      end
    end

    def set(key, value)
      Helpers::Invocation.raise_on_error(SDK::API.einstellung_setzen(key, value))
      true
    end
  end
end
