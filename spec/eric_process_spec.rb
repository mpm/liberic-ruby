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

  describe "actions" do
    # Nothing is sent: EricBearbeiteVorgang is replaced to see its arguments.
    before do
      @arguments = nil
      allow(Liberic::SDK::API).to receive(:bearbeite_vorgang) do |*args|
        @arguments = args
        Liberic::SDK::Fehlercodes::ERIC_OK
      end
    end

    def flags
      value = @arguments[2]
      value.is_a?(Symbol) ? Liberic::SDK::Types::BearbeitungFlag[value] : value
    end

    def print_params
      @arguments[3]
    end

    validiere = 1 << 1
    sende = 1 << 2
    drucke = 1 << 5
    pruefe_hinweise = 1 << 7

    # Flags and vorschau (nil: no print parameters) from the ERiC developer
    # handbook, Tabelle 6-2.
    {
      validate: [validiere, nil],
      validate_with_hints: [validiere | pruefe_hinweise, nil],
      print: [drucke, 1],
      submit: [sende, nil],
      print_and_submit: [validiere | sende | drucke, 0]
    }.each do |action, (expected_flags, vorschau)|
      it "passes flags #{expected_flags} and #{vorschau ? "vorschau=#{vorschau}" : "no print parameters"} for #{action}" do
        Liberic::Process.new(example_xml, type).execute(action: action, filename: "out.pdf")

        expect(flags).to eq(expected_flags)
        if vorschau
          expect(print_params[:vorschau]).to eq(vorschau)
          expect(print_params[:pdfName].read_string).to eq("out.pdf")
        else
          expect(print_params).to be_nil
        end
      end
    end

    it "passes the encryption parameters for an authenticated :print_and_submit" do
      encryption = Object.new
      Liberic::Process.new(example_xml, type).execute(action: :print_and_submit, pdf: :memory, encryption: encryption)

      expect(@arguments[4]).to equal(encryption)
      expect(print_params[:pdfCallback]).not_to be_null
    end

    it "passes draft: true to ERiC for :print_and_submit, which ERiC rejects" do
      Liberic::Process.new(example_xml, type).execute(action: :print_and_submit, filename: "out.pdf", draft: true)

      expect(print_params[:vorschau]).to eq(1)
    end

    it "treats :print_and_submit_auth as a deprecated alias of :print_and_submit" do
      deprecated = Warning[:deprecated]
      Warning[:deprecated] = true
      expect { Liberic::Process.new(example_xml, type).execute(action: :print_and_submit_auth, filename: "out.pdf") }
        .to output(/:print_and_submit_auth is deprecated; use :print_and_submit/).to_stderr

      expect(flags).to eq(validiere | sende | drucke)
      expect(print_params[:vorschau]).to eq(0)
    ensure
      Warning[:deprecated] = deprecated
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

  # Sends the SDK example as a test case to ELSTER (ERiC developer handbook,
  # chapter 6.5): Testmerker 700000004 (deleted on arrival), the Bavarian
  # Testfinanzamt 9198 instead of the example's real office 9181, and the
  # SDK's test certificate. Runs only with ERIC_SEND_SPECS=1.
  context "sending a test case to ELSTER (ERIC_SEND_SPECS=1)" do
    before { EricSdk.send_specs!(self) }

    let(:xml) do
      test_case = with_hersteller_id(example_xml, EricSdk.hersteller_id!(self))
        .sub('<Empfaenger id="F">9181</Empfaenger>', '<Empfaenger id="F">9198</Empfaenger>')
        .sub("<StNr>9181081508155</StNr>", "<StNr>9198081508152</StNr>")
      # Never send anything that is not a test case for the Testfinanzamt.
      raise "not a test case" unless test_case.include?("<Testmerker>700000004</Testmerker>")
      raise "not for the Testfinanzamt" unless test_case.include?('<Empfaenger id="F">9198</Empfaenger>') &&
        !test_case.include?("9181")
      test_case
    end
    let(:certificate) { Liberic::Certificate.new(EricSdk.test_certificate, "123456") }

    after { certificate.release_handle! if Liberic.booted? }

    def print_and_submit(options = {})
      certificate.encryption_params do |params|
        Liberic::Process.new(xml, type).execute(action: :print_and_submit, encryption: params, **options)
      end
    end

    it "sends the filing and returns its PDF with :print_and_submit" do
      result = print_and_submit(pdf: :memory)

      expect(result).to be_ok, "#{result.error}: #{result[:result]}"
      expect(result[:result]).to include("<Telenummer>", "<TransferTicket>")
      expect(result[:server_result]).to include("<Testmerker>700000004</Testmerker>")
      expect(result.pdfs).not_to be_empty
      expect(result.pdfs.values).to all(start_with("%PDF-"))
    end

    it "rejects draft: true before sending" do
      result = print_and_submit(pdf: :memory, draft: true)

      expect(result.error).to eq("ERIC_GLOBAL_UNGUELTIGER_PARAMETER")
      expect(result[:server_result]).to eq("")
      expect(result.pdfs).to be_empty
    end
  end
end
