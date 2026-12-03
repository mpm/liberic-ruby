module Liberic
  # +Certificate+ encapsulates functionality regarding certificates (for signing).
  # An instance of Certificate is passed on to +EricBearbeiteVorgang()+ where necessary.
  class Certificate
    attr_reader :features, :handle

    # Bits of +iInfoPinSupport+ as returned by +EricGetHandleToCertificate()+
    # (see the ERiC API reference). A value without any of the +PIN_REQUIRED_*+
    # bits means that no PIN is needed.
    PIN_REQUIRED_FOR_SIGNATURE       = 0x01
    PIN_REQUIRED_FOR_DECRYPTION      = 0x02
    PIN_REQUIRED_FOR_CERT_ENCRYPTION = 0x04
    PIN_REQUIRED_MASK = PIN_REQUIRED_FOR_SIGNATURE | PIN_REQUIRED_FOR_DECRYPTION | PIN_REQUIRED_FOR_CERT_ENCRYPTION
    PIN_STATUS_OK                    = 0x10
    PIN_STATUS_LAST_ATTEMPT_FAILED   = 0x20
    PIN_STATUS_LOCK_ON_NEXT_FAILURE  = 0x40
    PIN_STATUS_LOCKED                = 0x80

    # +cert_file+ path to a pfx file (Portal-Zertifikat)
    # +pin+ the pin for the certificate (if applicable, string)
    def initialize(cert_file, pin)
      @pin = pin
      @issued_encryption_params = []
      ch = FFI::MemoryPointer.new(:uint32, 1)
      cert_feature_flag_pointer = FFI::MemoryPointer.new(:uint32, 1)

      Liberic::Helpers::Invocation.raise_on_error(
        Liberic::SDK::API.get_handle_to_certificate(ch, cert_feature_flag_pointer, cert_file)
      )

      @handle = ch.get_uint32(0)
      @features = PinFeatures.from_flags(cert_feature_flag_pointer.get_uint32(0))
    end

    # Returns the result of +EricHoleZertifikatEigenschaften()+
    # This will be XML describing fields and properties associated with the certificate.
    def properties
      Helpers::Invocation.with_result_buffer do |buffer_handle|
        SDK::API.hole_zertifikat_eigenschaften(@handle, @pin, buffer_handle)
      end
    end

    # Returns a +SDK::Types::VerschluesselungsParameter+ data structure that can be passed on to
    # Process#execute.
    #
    # The struct keeps its own native copy of the PIN. That copy is overwritten
    # with zero bytes by +release_handle!+, or after the block if one is given:
    #
    #   cert.encryption_params do |params|
    #     filing.execute(action: :submit, encryption: params)
    #   end
    def encryption_params
      params = SDK::Types::VerschluesselungsParameter.new

      params[:version] = 3
      params[:zertifikatHandle] = @handle
      params.set_string(:pin, @pin)

      return remember_encryption_params(params) unless block_given?

      begin
        yield params
      ensure
        params.wipe_pin!
      end
    end

    # Closes the certificate handle and wipes the PIN copies of all
    # encryption params created by this certificate.
    def release_handle!
      @issued_encryption_params.each(&:wipe_pin!)
      @issued_encryption_params.clear
      SDK::API.close_handle_to_certificate(@handle)
    end

    private

    def remember_encryption_params(params)
      @issued_encryption_params << params
      params
    end
  end

  PinFeatures = Struct.new(
    :no_pin,
    :requires_pin_for_signature,
    :requires_pin_for_decryption,
    :requires_pin_for_cert_decryption,
    :supports_pin_check,
    :supports_last_attempt_failed,
    :supports_pin_lock_on_next_fail,
    :supports_pin_is_locked
  ) do
    def self.from_flags(flags)
      new(
        (flags & Certificate::PIN_REQUIRED_MASK).zero?,
        (flags & Certificate::PIN_REQUIRED_FOR_SIGNATURE) != 0,
        (flags & Certificate::PIN_REQUIRED_FOR_DECRYPTION) != 0,
        (flags & Certificate::PIN_REQUIRED_FOR_CERT_ENCRYPTION) != 0,
        (flags & Certificate::PIN_STATUS_OK) != 0,
        (flags & Certificate::PIN_STATUS_LAST_ATTEMPT_FAILED) != 0,
        (flags & Certificate::PIN_STATUS_LOCK_ON_NEXT_FAILURE) != 0,
        (flags & Certificate::PIN_STATUS_LOCKED) != 0
      )
    end
  end
end
