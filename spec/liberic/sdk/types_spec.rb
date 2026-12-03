require "ffi"
require "logger"
require "liberic/sdk/types"

RSpec.describe Liberic::SDK::Types do
  describe Liberic::SDK::Types::DruckParameter do
    it "matches the ERIC version-4 print parameter fields" do
      expect(described_class.members).to eq([
        :version,
        :vorschau,
        :duplexDruck,
        :pdfName,
        :fussText,
        :pdfCallback,
        :pdfCallbackBenutzerdaten
      ])
    end
  end

  it "defines the ERIC processing flags" do
    flags = described_class::BearbeitungFlag

    expect(flags[:validiere]).to eq(1 << 1)
    expect(flags[:sende]).to eq(1 << 2)
    expect(flags[:drucke]).to eq(1 << 5)
    expect(flags[:pruefe_hinweise]).to eq(1 << 7)
    expect(flags[:validiere_ohne_freigabedatum]).to eq(1 << 8)
  end
end

RSpec.describe Liberic::SDK::Types::StringMembers do
  it "keeps the native copy of a string alive with the struct" do
    params = Liberic::SDK::Types::DruckParameter.new
    params.set_string(:pdfName, "/tmp/out.pdf")
    # Allocate and collect garbage: the copy must survive because the struct
    # holds the MemoryPointer, not only its address.
    10_000.times { FFI::MemoryPointer.from_string("x" * 64) }
    GC.start(full_mark: true, immediate_sweep: true)

    expect(params[:pdfName].read_string).to eq("/tmp/out.pdf")
  end

  it "stores NULL for nil" do
    params = Liberic::SDK::Types::VerschluesselungsParameter.new
    params.set_string(:pin, nil)

    expect(params[:pin]).to be_null
  end

  it "wipes the PIN copy" do
    params = Liberic::SDK::Types::VerschluesselungsParameter.new
    pointer = params.set_string(:pin, "123456")
    params.wipe_pin!

    expect(pointer.read_bytes(7)).to eq("\0" * 7)
  end
end
