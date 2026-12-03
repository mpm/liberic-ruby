require "ffi"
require "logger"
require "liberic/sdk/fehlercodes"
require "liberic/sdk/types"
require "liberic/helpers"
require "liberic/process"

RSpec.describe Liberic::Process::Result do
  subject(:result) { described_class.new(code: code, result: "<Fehler/>", server_result: "") }

  context "with ERIC_OK" do
    let(:code) { 0 }

    it "is ok and has no error name" do
      expect(result).to be_ok
      expect(result.error).to be_nil
    end
  end

  context "with an error code" do
    let(:code) { 610001002 }

    it "is not ok and names the code" do
      expect(result).not_to be_ok
      expect(result.code).to eq(610001002)
      expect(result.error).to eq("ERIC_GLOBAL_PRUEF_FEHLER")
    end

    it "behaves like the hash returned by earlier versions" do
      expect(result).to be_a(Hash)
      expect(result).to eq(result: "<Fehler/>", server_result: "")
      expect(result.keys).to eq([:result, :server_result])
      expect(result[:result]).to eq("<Fehler/>")
      expect(result.result).to eq("<Fehler/>")
      expect(result.server_result).to eq("")
    end

    it "shows the code when inspected" do
      expect(result.inspect).to include("code=610001002", "ERIC_GLOBAL_PRUEF_FEHLER")
    end
  end

  context "with ERIC_GLOBAL_HINWEISE" do
    let(:code) { 610001003 }

    it "is ok and reports hints" do
      expect(result).to be_ok
      expect(result).to be_hints
      expect(result.error).to be_nil
    end
  end

  context "without PDFs in memory" do
    let(:code) { 0 }

    it "has no PDFs and keeps the hash keys of earlier versions" do
      expect(result.pdfs).to eq({})
      expect(result).not_to be_hints
      expect(result.keys).to eq([:result, :server_result])
    end
  end

  context "with a code unknown to the gem" do
    let(:code) { 42 }

    it "still names the code" do
      expect(result.error).to eq("ERIC_UNKNOWN_CODE_42")
    end
  end
end

RSpec.describe Liberic::Process::ProcessingError do
  it "carries the result, the code and its name" do
    result = Liberic::Process::Result.new(code: 610301202, result: "", server_result: "")
    error = described_class.new(result)

    expect(error).to be_a(Liberic::Process::ExecutionError)
    expect(error.message).to eq("ERIC_IO_TESTHERSTELLERID_GESPERRT (610301202)")
    expect(error.code).to eq(610301202)
    expect(error.error).to eq("ERIC_IO_TESTHERSTELLERID_GESPERRT")
    expect(error.result).to equal(result)
  end
end

RSpec.describe Liberic::Helpers::Invocation::Error do
  it "keeps the code name as message and exposes code and buffer" do
    error = described_class.new(code: 610301200, buffer: "Schema error")

    expect(error.message).to eq("ERIC_IO_READER_SCHEMA_VALIDIERUNGSFEHLER")
    expect(error.code).to eq(610301200)
    expect(error.error).to eq("ERIC_IO_READER_SCHEMA_VALIDIERUNGSFEHLER")
    expect(error.buffer).to eq("Schema error")
  end

  it "accepts a plain message" do
    expect(described_class.new("custom").message).to eq("custom")
  end
end
