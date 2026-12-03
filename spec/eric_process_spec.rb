require "tmpdir"
require "liberic/core"

# Runs Liberic::Process against the installed ERiC SDK, using the SDK's
# income tax example. Reference values were measured with ERiC 43.5.4.0.
RSpec.describe "Liberic::Process with the installed ERiC SDK" do
  before { EricSdk.require!(self) }

  let(:type) { "ESt_2020" }
  let(:example_xml) do
    skip "the installed ERiC SDK does not include #{EricSdk.example_filing}" unless File.file?(EricSdk.example_filing)
    File.read(EricSdk.example_filing, encoding: "UTF-8")
  end

  def with_hersteller_id(xml, id)
    xml.sub(%r{<HerstellerID>\d+}, "<HerstellerID>#{id}")
  end

  describe "#check" do
    it "raises with the schema error for an unknown element" do
      xml = example_xml.sub("<Vorsatz>", "<Unbekannt/><Vorsatz>")

      expect { Liberic::Process.new(xml, type).check }.to raise_error(Liberic::Helpers::Invocation::Error) { |error|
        expect(error.code).to eq(Liberic::SDK::Fehlercodes::ERIC_IO_READER_SCHEMA_VALIDIERUNGSFEHLER)
        expect(error.message).to eq("ERIC_IO_READER_SCHEMA_VALIDIERUNGSFEHLER")
        expect(error.buffer).to include("Unbekannt")
      }
    end
  end

  describe "transferHandle" do
    # Nothing is sent: EricBearbeiteVorgang is replaced to see its arguments.
    before do
      @transfer_handle_argument = :unset
      allow(Liberic::SDK::API).to receive(:bearbeite_vorgang) do |*args|
        @transfer_handle_argument = args[5]
        Liberic::SDK::Fehlercodes::ERIC_OK
      end
    end

    it "is NULL when sending, as ERiC requires outside a Datenabholung" do
      Liberic::Process.new(example_xml, type).execute(action: :submit)

      expect(@transfer_handle_argument).to be_nil
    end

    it "passes a TransferHandle for a Datenabholung" do
      handle = Liberic::Process::TransferHandle.new
      Liberic::Process.new(example_xml, type).execute(action: :submit, transfer_handle: handle)

      expect(@transfer_handle_argument).to equal(handle)
      expect(handle.value).to eq(0)
      expect(handle.to_ptr).to be_a(FFI::MemoryPointer)
    end
  end

  describe "PDF options" do
    it "rejects :filename together with pdf: :memory" do
      expect { Liberic::Process.new(example_xml, type).execute(action: :print, pdf: :memory, filename: "x.pdf") }
        .to raise_error(Liberic::Process::ExecutionError, /either :filename or pdf: :memory/)
    end

    it "rejects unknown pdf values" do
      expect { Liberic::Process.new(example_xml, type).execute(action: :print, pdf: :stdout) }
        .to raise_error(Liberic::Process::ExecutionError, /Invalid pdf option/)
    end

    it "raises an exception from the PDF callback after ERiC returns" do
      exploding_name = Object.new
      def exploding_name.hash = raise(ArgumentError, "boom")

      allow(Liberic::SDK::API).to receive(:generate_pdf_callback).and_wrap_original do |original, &block|
        function = original.call(&block)
        # Call the callback as ERiC would, with a key the Hash cannot store.
        data = FFI::MemoryPointer.from_string("%PDF-")
        expect(block.call(exploding_name, data.read_bytes(5))).to eq(1)
        function
      end
      allow(Liberic::SDK::API).to receive(:bearbeite_vorgang).and_return(Liberic::SDK::Fehlercodes::ERIC_PRINT_PDFCALLBACK)

      expect { Liberic::Process.new(example_xml, type).execute(action: :print, pdf: :memory) }
        .to raise_error(ArgumentError, "boom")
    end
  end

  context "with the SDK's blocked test manufacturer ID 74931" do
    it "reports ERIC_IO_TESTHERSTELLERID_GESPERRT instead of an empty success" do
      result = Liberic::Process.new(example_xml, type).execute(action: :validate)

      expect(result).not_to be_ok
      expect(result.code).to eq(610301202)
      expect(result.error).to eq("ERIC_IO_TESTHERSTELLERID_GESPERRT")
      expect(result[:result]).to eq("")
    end

    it "raises from execute!" do
      expect { Liberic::Process.new(example_xml, type).execute! }
        .to raise_error(Liberic::Process::ProcessingError, "ERIC_IO_TESTHERSTELLERID_GESPERRT (610301202)")
    end
  end

  context "with an own manufacturer ID (ERIC_HERSTELLER_ID)" do
    let(:xml) { with_hersteller_id(example_xml, EricSdk.hersteller_id!(self)) }

    it "validates the example filing" do
      result = Liberic::Process.new(xml, type).execute!(action: :validate)

      expect(result).to be_ok
      expect(result.code).to eq(0)
      expect(result.error).to be_nil
    end

    it "reports rule violations with ERIC_GLOBAL_PRUEF_FEHLER" do
      invalid = xml.sub("<E0100401>09.04.1982</E0100401>", "<E0100401>09.04.2099</E0100401>")
      result = Liberic::Process.new(invalid, type).execute(action: :validate)

      expect(result.error).to eq("ERIC_GLOBAL_PRUEF_FEHLER")
      expect(result.code).to eq(610001002)
      expect(result[:result]).to include(
        "<FehlerRegelpruefung>", "<Feldidentifikator>", "<VordruckZeilennummer>", "<RegelName>", "<Text>"
      )
    end

    it "writes a PDF" do
      Dir.mktmpdir("liberic-print") do |directory|
        filename = File.join(directory, "est_2020.pdf")
        result = Liberic::Process.new(xml, type).execute(action: :print, filename: filename, footer: "liberic spec")

        expect(result).to be_ok, "#{result.error}: #{result[:result]}"
        expect(File.binread(filename, 5)).to eq("%PDF-")
      end
    end

    it "requires a filename for printing" do
      result = Liberic::Process.new(xml, type).execute(action: :print)

      expect(result.error).to eq("ERIC_GLOBAL_NULL_PARAMETER")
    end

    it "returns the PDF in memory with pdf: :memory" do
      Dir.mktmpdir("liberic-print") do |directory|
        result = Dir.chdir(directory) { Liberic::Process.new(xml, type).execute(action: :print, pdf: :memory) }

        expect(result).to be_ok, "#{result.error}: #{result[:result]}"
        expect(result.pdfs.keys).to eq(["adfjasldkfuweor456asvs"]) # the example's Nutzdatenticket
        expect(result.pdfs.values.first).to start_with("%PDF-")
        expect(result.pdfs.values.first.encoding).to eq(Encoding::BINARY)
        expect(Dir.children(directory)).to be_empty
      end
    end

    it "converts the footer to UTF-8" do
      footer = "Grüße".encode("ISO-8859-1")
      result = Liberic::Process.new(xml, type).execute(action: :print, pdf: :memory, footer: footer)

      expect(result).to be_ok, "#{result.error}: #{result[:result]}"
    end

    it "reports errors and hints in one call with :validate_with_hints" do
      valid = Liberic::Process.new(xml, type).execute!(action: :validate_with_hints)
      expect(valid).to be_ok
      expect(valid).to be_hints
      expect(valid.code).to eq(610001003)
      expect(valid[:result]).to include("<Hinweis>")

      invalid_xml = xml.sub("<E0100401>09.04.1982</E0100401>", "<E0100401>09.04.2099</E0100401>")
      invalid = Liberic::Process.new(invalid_xml, type).execute(action: :validate_with_hints)
      expect(invalid.error).to eq("ERIC_GLOBAL_PRUEF_FEHLER")
      expect(invalid[:result]).to include("<FehlerRegelpruefung>", "<Hinweis>")
    end
  end
end
