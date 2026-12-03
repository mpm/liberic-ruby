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
      # ERiC's return code.
      attr_reader :code

      # The PDFs created with <tt>pdf: :memory</tt>, as a Hash from ERiC's
      # name of each PDF (the Nutzdatenticket of the data block, or
      # "Uebertragungsprotokoll") to its content (a binary String). Empty
      # otherwise.
      attr_reader :pdfs

      def initialize(code:, result:, server_result:, pdfs: {})
        super()
        @code = code
        @pdfs = pdfs
        self[:result] = result
        self[:server_result] = server_result
      end

      # +true+ if ERiC found no errors: the return code is +ERIC_OK+, or
      # +ERIC_GLOBAL_HINWEISE+, which ERiC returns only for the action
      # +:validate_with_hints+ when it found hints but no errors.
      def ok?
        code == SDK::Fehlercodes::ERIC_OK || hints?
      end

      # +true+ if ERiC returned +ERIC_GLOBAL_HINWEISE+: the data has no errors,
      # and the +<Hinweis>+ elements in +:result+ list hints.
      def hints?
        code == SDK::Fehlercodes::ERIC_GLOBAL_HINWEISE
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

    # The +EricTransferHandle+ that bundles the calls of a Datenabholung
    # (request, retrieval and optional acknowledgement). Create one per
    # Datenabholung and pass it to every call with +:transfer_handle+:
    #
    #   handle = Liberic::Process::TransferHandle.new
    #   request = Liberic::Process.new(request_xml, type).execute(action: :submit, encryption: params, transfer_handle: handle)
    #   retrieval = Liberic::Process.new(retrieval_xml, type).execute(action: :submit, encryption: params, transfer_handle: handle)
    #
    # ERiC requires NULL for all other use cases, which +execute+ passes
    # without +:transfer_handle+.
    class TransferHandle
      def initialize
        @pointer = FFI::MemoryPointer.new(:uint32, 1) # zero-filled, as ERiC requires
      end

      # The handle's current value, set by ERiC.
      def value
        @pointer.get_uint32(0)
      end

      def to_ptr
        @pointer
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
    # ERiC's error text, one line per error, for example
    # <tt>EC(1000): Fehler: EDS-XML in Zeile 39 in Spalte 40: ...</tt>.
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
    #   * +:validate_with_hints+ validate the tax filing and return errors and hints (+<Hinweis>+ elements,
    #     see +Result#hints?+) in one call (local processing only)
    #   * +:print+ validate the tax filing and create summary PDF
    #   * +:print_and_submit+ validate the tax filing, create summary PDF and submit filing to ELSTER (server).
    #   * +:submit+ validate and submit the tax filing without creating a PDF
    #
    # Options for controlling the PDF output (printing)
    #
    #   * +:filename+     (path of the PDF file to create)
    #   * +:pdf+          (set to +:memory+ to receive the PDFs in +Result#pdfs+ instead of a file;
    #                     do not pass +:filename+ then)
    #   * +:draft+        (set to +false+ to remove the the text "*** ENTWURF ***" on every page)
    #   * +:footer+       (set a string that will be printed on ever page footer, at most 30 characters;
    #                     see the README for the characters ERiC accepts)
    #   * +:duplex+       (set to +true+ to generate pages for duplex printing (alternating margin left and right)
    #
    # Other options
    #   * +:encryption+  An instance of +SDK::Types::VerschluesselungsParameter+ (Leave this empty when requesting BescheidRueckuebermittlung with CEZ (locally generated certificate))
    #                    See +Certificate#encryption_params+.
    #   * +:transfer_handle+ A +TransferHandle+, only for the calls of a Datenabholung.
    #
    # ERiC 43 has no default directory for PDFs. An action that prints needs
    # +:filename+ or <tt>pdf: :memory</tt>; without either, it returns
    # +ERIC_GLOBAL_NULL_PARAMETER+ (measured with ERiC 43.5.4.0). A relative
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
    #   result = filing.execute(action: :print, pdf: :memory)
    #   result.pdfs # => {"<Nutzdatenticket>" => "%PDF-1.4..."}
    #
    # *WARNING* method signature and parameters are WIP and subject to change
    def execute(options = {})
      action = options[:action] ||= :validate
      eric_action = ACTIONS[action] || (raise ExecutionError.new("Invalid action: #{action}. Valid actions are #{ACTIONS.keys.join(', ')}"))
      pdfs = {}
      print_params = create_print_params(options, pdfs)
      server_buffer = SDK::API.rueckgabepuffer_erzeugen
      begin
        code, result = Helpers::Invocation.call_with_result_buffer do |local_buffer|
          SDK::API.bearbeite_vorgang(@xml, @type,
            eric_action,
            (PRINTS.include?(action) ? print_params : nil),
            options[:encryption],
            options[:transfer_handle],
            local_buffer,
            server_buffer)
        end
        raise @pdf_callback_error if @pdf_callback_error
        Result.new(code: code, result: result, server_result: SDK::API.rueckgabepuffer_inhalt(server_buffer), pdfs: pdfs)
      ensure
        @pdf_callback_error = nil
        SDK::API.rueckgabepuffer_freigeben(server_buffer)
      end
    end

    # Like +execute+, but raises +ProcessingError+ unless +Result#ok?+.
    # The exception carries the +Result+ (code, name and buffer contents).
    def execute!(options = {})
      result = execute(options)
      raise ProcessingError.new(result) unless result.ok?
      result
    end

    private

    flags = SDK::Types::BearbeitungFlag
    ACTIONS = {
      validate: :validiere,
      # ERIC_PRUEFE_HINWEISE alone skips validation, so it is always combined
      # with ERIC_VALIDIERE.
      validate_with_hints: flags[:validiere] | flags[:pruefe_hinweise],
      print: :drucke,
      print_and_submit: :sende,
      submit: :sende,
      print_and_submit_auth: :sende_auth
    }.freeze

    # Actions that pass the print parameters to ERiC.
    PRINTS = %i[print print_and_submit print_and_submit_auth].freeze

    # The returned struct holds references to the native copies of
    # +:filename+ and +:footer+ and to the PDF callback, so they stay
    # allocated while it is in use. With <tt>pdf: :memory</tt> the callback
    # adds the PDFs to +pdfs+.
    def create_print_params(options, pdfs)
      params = SDK::Types::DruckParameter.new
      params[:version]     = 4
      params[:duplexDruck] = options[:duplex] ? 1 : 0
      params[:vorschau]    = options.has_key?(:draft) ? (options[:draft] ? 1 : 0) : 1
      params.set_string(:pdfName, options[:filename]) if options[:filename]
      # ERiC expects the footer in UTF-8.
      params.set_string(:fussText, options[:footer].to_s.encode(Encoding::UTF_8)) if options[:footer]
      case options[:pdf]
      when nil, :file
      when :memory
        raise ExecutionError.new('Pass either :filename or pdf: :memory, not both') if options[:filename]
        params.set_pdf_callback(pdf_callback(pdfs))
      else
        raise ExecutionError.new("Invalid pdf option: #{options[:pdf].inspect}. Valid values are :file, :memory")
      end
      params
    end

    # ERiC cannot unwind a Ruby exception raised in the callback. It is kept
    # and raised by +execute+ after ERiC returns; ERiC aborts printing with
    # ERIC_PRINT_PDFCALLBACK.
    def pdf_callback(pdfs)
      SDK::API.generate_pdf_callback do |name, data|
        pdfs[name] = data
        0
      rescue Exception => error # rubocop:disable Lint/RescueException
        @pdf_callback_error = error
        1
      end
    end
  end
end
