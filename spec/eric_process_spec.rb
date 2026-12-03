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

      expect(result.error).to eq("ERIC_GLOBAL_UNGUELTIGER_PARAMETER")
    end
  end
end
