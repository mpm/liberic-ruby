require "liberic/core"

# Uses the software certificate that comes with the ERiC SDK examples.
RSpec.describe "Liberic::Certificate with the installed ERiC SDK" do
  before do
    EricSdk.require!(self)
    skip "the installed ERiC SDK does not include #{certificate_path}" unless File.file?(certificate_path)
  end

  let(:certificate_path) { File.join(EricSdk.home, "Beispiel", "ericdemo-java", "test-softidnr-pse.pfx") }
  let(:certificate) { Liberic::Certificate.new(certificate_path, "123456") }

  after { certificate.release_handle! if Liberic.booted? && File.file?(certificate_path) }

  it "decodes the PIN features" do
    expect(certificate.features.no_pin).to be(false)
    expect(certificate.features.requires_pin_for_signature).to be(true)
  end

  it "passes the PIN to ERiC through the encryption params and wipes it afterwards" do
    params = nil
    public_key = certificate.encryption_params do |encryption_params|
      params = encryption_params
      Liberic::Helpers::Invocation.with_result_buffer do |handle|
        Liberic::SDK::API.get_public_key(encryption_params, handle)
      end
    end

    expect(public_key).not_to be_empty
    expect(params[:pin].read_string).to eq("")
  end

  describe ".from_bytes" do
    it "opens the certificate from memory" do
      from_bytes = Liberic::Certificate.from_bytes(File.binread(certificate_path), "123456")
      begin
        public_key = from_bytes.encryption_params do |params|
          Liberic::Helpers::Invocation.with_result_buffer do |handle|
            Liberic::SDK::API.get_public_key(params, handle)
          end
        end

        expect(from_bytes.handle).to be > 0
        expect(from_bytes.features).to be_nil
        expect(public_key).not_to be_empty
      ensure
        from_bytes.release_handle!
      end
    end

    it "raises with ERiC's code for a wrong PIN" do
      expect { Liberic::Certificate.from_bytes(File.binread(certificate_path), "000000") }
        .to raise_error(Liberic::Helpers::Invocation::Error) { |error| expect(error.error).to start_with("ERIC_CRYPT_") }
    end

    it "wipes the native copies of container and PIN" do
      pointers = []
      allow(FFI::MemoryPointer).to receive(:from_string).and_wrap_original { |m, *args| m.call(*args).tap { |p| pointers << p } }
      allow(Liberic::SDK::API).to receive(:zertifikat_oeffnen_aus_bytes).and_wrap_original do |original, *args|
        pointers << args[1]
        original.call(*args)
      end

      Liberic::Certificate.from_bytes(File.binread(certificate_path), "123456").release_handle!

      expect(pointers.size).to eq(2)
      pointers.each { |pointer| expect(pointer.read_bytes(pointer.size)).to eq("\0" * pointer.size) }
    end
  end

  it "wipes issued encryption params on release_handle!" do
    params = certificate.encryption_params
    expect(params[:pin].read_string).to eq("123456")

    certificate.release_handle!
    expect(params[:pin].read_string).to eq("")
  end
end
