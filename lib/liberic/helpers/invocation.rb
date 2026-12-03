module Liberic
  module Helpers
    module Invocation
      # Raised when an ERiC function returns a code other than +ERIC_OK+.
      #
      # The message is the name of the code (as in earlier versions); +code+,
      # +error+ and +buffer+ carry the numeric code, its name and the content
      # of the result buffer (if any).
      class Error < StandardError
        attr_reader :code, :buffer

        def initialize(message = nil, code: nil, buffer: nil)
          @code = code
          @buffer = buffer
          super(message || Invocation.error_name(code))
        end

        # The name of the ERiC return code, e.g. "ERIC_GLOBAL_PRUEF_FEHLER".
        def error
          Invocation.error_name(code) if code
        end
      end

      extend self

      def raise_on_error(value, buffer = nil)
        return value if value == SDK::Fehlercodes::ERIC_OK
        raise Error.new(code: value, buffer: buffer)
      end

      # Creates a result buffer, yields its handle and returns the buffer's
      # content.
      #
      # With +raise_on_error+ (the default), a return code of the block other
      # than +ERIC_OK+ raises +Error+, which carries the code and the buffer
      # content. With +raise_on_error = false+ the return code is ignored; use
      # +call_with_result_buffer+ to receive it.
      def with_result_buffer(raise_on_error = true, &block)
        code, result = call_with_result_buffer(&block)
        raise_on_error(code, result) if raise_on_error
        result
      end

      # Creates a result buffer, yields its handle and returns
      # <tt>[return_code, buffer_content]</tt>, where +return_code+ is the
      # block's value (the return code of the ERiC function called in it).
      def call_with_result_buffer
        handle = SDK::API.rueckgabepuffer_erzeugen
        begin
          code = yield(handle)
          [code, SDK::API.rueckgabepuffer_inhalt(handle)]
        ensure
          SDK::API.rueckgabepuffer_freigeben(handle)
        end
      end

      # The name of an ERiC return code, e.g. "ERIC_OK". Unknown codes are
      # returned as "ERIC_UNKNOWN_CODE_<code>".
      def error_name(code)
        SDK::Fehlercodes::CODES[code] || "ERIC_UNKNOWN_CODE_#{code}"
      end
    end
  end
end
