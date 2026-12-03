require "weakref"
require "liberic/core"

RSpec.describe Liberic::Certificate do
  before do
    stub_const("Liberic::SDK::API", double("certificate API",
      get_handle_to_certificate: 0, zertifikat_oeffnen_aus_bytes: 0, close_handle_to_certificate: 0))
  end

  def discarded_params_reference(certificate)
    # A finished thread avoids conservative references left on the native
    # stack by FFI from keeping the last allocated struct alive during GC.
    Thread.new { WeakRef.new(certificate.encryption_params) }.value
  end

  shared_examples "collectible encryption params" do
    it "allows discarded params to be garbage collected while the certificate stays open" do
      reference = discarded_params_reference(certificate)

      GC.start(full_mark: true, immediate_sweep: true)

      expect(reference.weakref_alive?).to be_falsey
    end

    it "keeps live PIN copies usable and wipes them on release after garbage collection" do
      params = certificate.encryption_params
      discarded_params_reference(certificate)
      GC.start(full_mark: true, immediate_sweep: true)

      expect(params[:pin].read_string).to eq("123456")
      certificate.release_handle!
      expect(params[:pin].read_bytes(7)).to eq("\0" * 7)
    end
  end

  context "opened from a file" do
    let(:certificate) { described_class.new("cert.pfx", "123456") }

    include_examples "collectible encryption params"
  end

  context "opened from bytes" do
    let(:certificate) { described_class.from_bytes("pkcs12 bytes", "123456") }

    include_examples "collectible encryption params"
  end
end

RSpec.describe Liberic::PinFeatures do
  it "reports that no PIN is needed when no PIN bit is set" do
    expect(described_class.from_flags(0x00).no_pin).to be(true)
    expect(described_class.from_flags(0x10).no_pin).to be(true)
  end

  it "decodes the PIN requirement and PIN status bits" do
    features = described_class.from_flags(0x01 | 0x04 | 0x20 | 0x80)

    expect(features.to_h).to eq(
      no_pin: false,
      requires_pin_for_signature: true,
      requires_pin_for_decryption: false,
      requires_pin_for_cert_decryption: true,
      supports_pin_check: false,
      supports_last_attempt_failed: true,
      supports_pin_lock_on_next_fail: false,
      supports_pin_is_locked: true
    )
  end
end
