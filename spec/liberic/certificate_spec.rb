require "ffi"
require "liberic/certificate"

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
