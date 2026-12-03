module Liberic
  # +Process+ encapsulates the main functionality of ERiC. (+eric_bearbeite_vorgang+).
  #
  # +Process+ must be initialized with an XML string containing the tax filing (or other data to be submitted) as well
  # as the type of case.
  #
  # +Process+ exposes the +check+ method to let ERiC check the validity of the supplied XML schema. An Exception is thrown if
  # validation fails.
  #
  # Calling +check+ is optional. See +execute+ to start the actual execution of the tax case. +execute+ will +check+ as well (not in this library,
  # but ERiC will do this
  class Process
    class ExecutionError < StandardError
    end

    # Raised by +execute!+ when ERiC returns a code other than +ERIC_OK+.
    # +result+ is the +Result+ of the call, including the result buffers.
    class ProcessingError < ExecutionError
      attr_reader :result

      def initialize(result)
        @result = result
        super("#{result.error} (#{result.code})")
      end

      def code
        result.code
      end

      def error
        result.error
      end
    end

    # The result of +execute+.
    #
    # For backwards compatibility this is a Hash with the keys +:result+ (the
    # content of ERiC's result buffer, an XML string or empty) and
    # +:server_result+ (the server's response, if anything was sent). In
    # addition it carries ERiC's return code:
    #
    #   result = filing.execute
    #   result.ok?       # => false
    #   result.code      # => 610001002
    #   result.error     # => "ERIC_GLOBAL_PRUEF_FEHLER" (nil if ok)
    #   result[:result]  # => "<EricBearbeiteVorgang ...><Fehler..."
    #
    # An empty +:result+ does not mean success: always check +ok?+.
    class Result < Hash
      attr_reader :code

      def initialize(code:, result:, server_result:)
        super()
        @code = code
        self[:result] = result
        self[:server_result] = server_result
      end

      def ok?
        code == SDK::Fehlercodes::ERIC_OK
      end

      # The name of the return code, e.g. "ERIC_GLOBAL_PRUEF_FEHLER", or +nil+
      # if the call succeeded.
      def error
        Helpers::Invocation.error_name(code) unless ok?
      end

      def result
        self[:result]
      end

      def server_result
        self[:server_result]
      end

      def inspect
        "#<#{self.class.name} code=#{code} error=#{error.inspect} #{super}>"
      end
    end

    def initialize(xml, type)
      @xml = xml
      @type = type
    end

    # Checks the XML against ERiC's schema (+EricCheckXML()+).
    #
    # Returns the (usually empty) content of the result buffer. Raises
    # +Helpers::Invocation::Error+ if the check fails; its +buffer+ contains
    # ERiC's error text.
    def check
      Helpers::Invocation.with_result_buffer do |handle|
        SDK::API.check_xml(@xml, @type, handle)
      end
    end

    # Executes the actual call to +EricBearbeiteVorgang()+ and returns a +Result+.
    #
    # The call does not raise if ERiC returns an error code; check +Result#ok?+
    # or use +execute!+.
    #
    # Taken an optional hash with an +:action+ parameter, which can be one of the following:
    #
    #   * +:validate+ validate the tax filing and return errors (local processing only)
    #   * +:print+ validate the tax filing and create summary PDF
    #   * +:print_and_submit+ validate the tax filing, create summary PDF and submit filing to ELSTER (server).
    #   * +:submit+ validate and submit the tax filing without creating a PDF
    #
    # Options for controlling the PDF output (printing)
    #
    #   * +:filename+     (path of the PDF file to create; required by ERiC whenever a PDF is created)
    #   * +:draft+        (set to +false+ to remove the the text "*** ENTWURF ***" on every page)
    #   * +:footer+       (set a string that will be printed on ever page footer)
    #   * +:duplex+       (set to +true+ to generate pages for duplex printing (alternating margin left and right)
    #
    # Other options
    #   * +:encryption+  An instance of +SDK::Types::VerschluesselungsParameter+ (Leave this empty when requesting BescheidRueckuebermittlung with CEZ (locally generated certificate))
    #                    See +Certificate#encryption_params+.
    #
    # ERiC 43 has no default directory for PDFs. Without +:filename+, an action
    # that prints returns +ERIC_GLOBAL_NULL_PARAMETER+ (measured with ERiC 43.5.4.0). A relative
    # +:filename+ is resolved against the current working directory.
    #
    # Some parameter combinations result in errors, for example +draft: false+
    # with test data. They are reported through +Result#code+.
    #
    # Example:
    #
    #   filing = Liberic::Process.new(xml_tax_filing, 'ESt_2020')
    #   result = filing.execute(action: :print, filename: '/tmp/est_2020.pdf')
    #   raise result.error unless result.ok?
    #
    # *WARNING* method signature and parameters are WIP and subject to change
    def execute(options = {})
      action = options[:action] ||= :validate
      eric_action = ACTIONS[action] || (raise ExecutionError.new("Invalid action: #{action}. Valid actions are #{ACTIONS.keys.join(', ')}"))
      is_sending = %w[submit print_and_submit print_and_submit_auth].include?(action.to_s)
      print_params = create_print_params(options)
      server_buffer = SDK::API.rueckgabepuffer_erzeugen
      begin
        code, result = Helpers::Invocation.call_with_result_buffer do |local_buffer|
          SDK::API.bearbeite_vorgang(@xml, @type,
            eric_action,
            (action == :submit ? nil : print_params),
            options[:encryption],
            (is_sending ? FFI::MemoryPointer.new(:uint32, 1) : nil), # transferHandle
            local_buffer,
            server_buffer)
        end
        Result.new(code: code, result: result, server_result: SDK::API.rueckgabepuffer_inhalt(server_buffer))
      ensure
        SDK::API.rueckgabepuffer_freigeben(server_buffer)
      end
    end

    # Like +execute+, but raises +ProcessingError+ unless ERiC returns +ERIC_OK+.
    # The exception carries the +Result+ (code, name and buffer contents).
    def execute!(options = {})
      result = execute(options)
      raise ProcessingError.new(result) unless result.ok?
      result
    end

    private

    ACTIONS = {
      validate: :validiere,
      print: :drucke,
      print_and_submit: :sende,
      submit: :sende,
      print_and_submit_auth: :sende_auth
    }

    # The returned struct holds references to the native copies of
    # +:filename+ and +:footer+, so they stay allocated while it is in use.
    def create_print_params(options)
      params = SDK::Types::DruckParameter.new
      params[:version]     = 4
      params[:duplexDruck] = options[:duplex] ? 1 : 0
      params[:vorschau]    = options.has_key?(:draft) ? (options[:draft] ? 1 : 0) : 1
      {pdfName: :filename,
       fussText: :footer}.each do |eric_param, ruby_param|
        params.set_string(eric_param, options[ruby_param]) if options[ruby_param]
      end
      params
    end
  end
end
