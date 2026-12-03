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

  it "wipes issued encryption params on release_handle!" do
    params = certificate.encryption_params
    expect(params[:pin].read_string).to eq("123456")

    certificate.release_handle!
    expect(params[:pin].read_string).to eq("")
  end
end
