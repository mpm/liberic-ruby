module Liberic
  module SDK
    module Types
      extend FFI::Library

      # Helpers for structs with +const char*+ members.
      #
      # A struct only stores the address of a string. The memory behind that
      # address must stay allocated as long as ERiC may read it, so the
      # +FFI::MemoryPointer+ is kept in the struct object itself.
      module StringMembers
        # Copies +value+ into native memory and stores its address in +member+.
        # +nil+ stores a NULL pointer.
        def set_string(member, value)
          @string_pointers ||= {}
          pointer = value.nil? ? nil : FFI::MemoryPointer.from_string(value.to_s)
          @string_pointers[member] = pointer
          self[member] = pointer || FFI::Pointer::NULL
          pointer
        end

        # Overwrites the native copy of +member+ with zero bytes.
        def wipe_string(member)
          pointer = @string_pointers && @string_pointers[member]
          pointer&.clear
          self
        end
      end

      class DruckParameter < FFI::Struct
        include StringMembers

        layout :version,     :uint, # Set version to 4
               :vorschau,    :uint,
               :duplexDruck, :uint,
               :pdfName,     :pointer,
               :fussText,    :pointer,
               :pdfCallback, :pointer,
               :pdfCallbackBenutzerdaten, :pointer

        # Stores +function+ (an +FFI::Function+ matching ERiC's
        # +EricPdfCallback+, see +SDK::API.generate_pdf_callback+) as
        # +pdfCallback+ and keeps a reference to it, so the garbage collector
        # cannot free it while ERiC may call it. +nil+ stores a NULL pointer,
        # and ERiC writes PDFs to +pdfName+.
        def set_pdf_callback(function)
          @pdf_callback = function
          self[:pdfCallback] = function || FFI::Pointer::NULL
          function
        end
      end

      class VerschluesselungsParameter < FFI::Struct
        include StringMembers

        layout :version,     :uint, # Set version to 3
               :zertifikatHandle, :uint,
               :pin,         :pointer

        # Overwrites the native copy of the PIN with zero bytes. The struct
        # cannot be used for signing afterwards.
        def wipe_pin!
          wipe_string(:pin)
        end
      end

      class ZertifikatParameter < FFI::Struct
        layout :version,     :uint, # Set version to 1
               :name,        :pointer,
               :land,        :pointer, # "DE" (optional)
               :ort,         :pointer, # Prefixed with zip code, i.e. "D-10179 Berlin"
               :address,     :pointer, # Street and number
               :email,       :pointer, # (optional)
               :organization,:pointer,
               :unit,        :pointer,
               :description, :pointer
      end

      BearbeitungFlag = enum(
        :validiere,                       (1 << 1),
        :sende,                           (1 << 2),
        :drucke,                          (1 << 5),
        :pruefe_hinweise,                 (1 << 7),
        :validiere_ohne_freigabedatum,    (1 << 8),
        # Not an ERiC flag: validiere | sende | drucke, kept for compatibility.
        # ERiC uses these flags for sending and printing with and without
        # authentication (Process action :print_and_submit).
        :sende_auth,  ('00100110'.to_i(2))
      )

      ERIC_LOG_ERROR = 4
      ERIC_LOG_WARN  = 3
      ERIC_LOG_INFO  = 2
      ERIC_LOG_DEBUG = 1
      ERIC_LOG_TRACE = 0

      LOGGER_SEVERITY = {
        ERIC_LOG_ERROR => Logger::ERROR,
        ERIC_LOG_WARN  => Logger::WARN,
        ERIC_LOG_INFO  => Logger::INFO,
        ERIC_LOG_DEBUG => Logger::DEBUG,
        ERIC_LOG_TRACE => Logger::DEBUG
      }
    end
  end
end
