require "fileutils"
require "rake"
require "stringio"
require "tmpdir"
require "zip"
require "liberic/eric_installer"

RSpec.describe Liberic::EricInstaller do
  subject(:installer) { described_class.new(version: version, root: root, output: output) }

  let(:version) { "43.5.4.0" }
  let(:root) { Dir.mktmpdir("liberic-installer") }
  let(:output) { StringIO.new }

  after { FileUtils.remove_entry(root) }

  it "derives artifact URLs from the full version and its major version" do
    expect(installer.urls).to eq([
      "https://download.elster.de/download/eric/eric_43/ERiC-43.5.4.0-Linux-x86_64.jar",
      "https://download.elster.de/download/eric/eric_43/ERiC-43.5.4.0-Dokumentation.zip",
      "https://download.elster.de/download/eric/eric_43/ERiC-43.5.4.0-Schemadokumentation.zip"
    ])
  end

  it "builds installation paths for the selected version" do
    expect(installer.downloads_path).to eq(File.join(root, ".eric", "downloads"))
    expect(installer.sdk_home).to eq(File.join(root, ".eric", "ERiC-43.5.4.0", "Linux-x86_64"))
    expect(installer.expected_library).to eq(File.join(installer.sdk_home, "lib", "libericapi.so"))
  end

  it "extracts cached artifacts and leaves an idempotent completed installation" do
    FileUtils.mkdir_p(installer.downloads_path)
    write_zip(
      File.join(installer.downloads_path, "ERiC-#{version}-Linux-x86_64.jar"),
      "ERiC-#{version}/Linux-x86_64/lib/libericapi.so" => "fixture library"
    )
    write_zip(
      File.join(installer.downloads_path, "ERiC-#{version}-Dokumentation.zip"),
      "ERiC-#{version}/Dokumentation/readme.html" => "fixture docs"
    )
    write_zip(
      File.join(installer.downloads_path, "ERiC-#{version}-Schemadokumentation.zip"),
      "ERiC-#{version}/Schemadokumentation/schema.html" => "fixture schema"
    )

    expect(installer).not_to receive(:download)
    expect(installer.install).to eq(installer.sdk_home)
    expect(File.read(installer.expected_library)).to eq("fixture library")
    expect(File.read(File.join(root, ".eric", "ERiC-#{version}", "Dokumentation", "readme.html"))).to eq("fixture docs")
    expect(File.read(File.join(root, ".eric", "ERiC-#{version}", "Schemadokumentation", "schema.html"))).to eq("fixture schema")

    File.write(installer.expected_library, "keep existing installation")
    expect(installer.install).to eq(installer.sdk_home)
    expect(File.read(installer.expected_library)).to eq("keep existing installation")
  end

  it "extracts into the install root regardless of the current directory" do
    archive = File.join(root, "sdk.zip")
    write_zip(archive, "ERiC-#{version}/Linux-x86_64/lib/libericapi.so" => "fixture library")

    Dir.mktmpdir("liberic-cwd") do |cwd|
      Dir.chdir(cwd) { installer.extract(archive) }
      expect(Dir.children(cwd)).to be_empty
    end
    expect(File.read(installer.expected_library)).to eq("fixture library")
  end

  it "rejects archive entries that leave the install root" do
    archive = File.join(root, "evil.zip")
    write_zip(archive, "../outside.txt" => "escaped")

    expect { installer.extract(archive) }
      .to raise_error(described_class::InstallError, %r{unsafe entry "\.\./outside\.txt"})
    expect(File.exist?(File.join(root, "outside.txt"))).to be(false)
  end

  it "rejects nested entries that leave the install root" do
    archive = File.join(root, "evil.zip")
    write_zip(archive, "ERiC-#{version}/../../outside.txt" => "escaped")

    expect { installer.extract(archive) }
      .to raise_error(described_class::InstallError, /unsafe entry/)
    expect(File.exist?(File.join(root, "outside.txt"))).to be(false)
  end

  it "refuses rubyzip versions with the path traversal vulnerability" do
    stub_const("Zip::VERSION", "3.3.9")
    archive = File.join(root, "sdk.zip")
    write_zip(archive, "file.txt" => "contents")

    expect { installer.extract(archive) }
      .to raise_error(described_class::InstallError, /rubyzip >= 3\.4 is required \(found 3\.3\.9\)/)
  end

  it "installs below the current directory by default" do
    Dir.chdir(root) do
      expect(described_class.new(output: output).install_root).to eq(File.join(Dir.pwd, ".eric"))
    end
  end

  it "reports invalid ZIP archives clearly" do
    path = File.join(root, "broken.zip")
    File.write(path, "not a zip")

    expect { installer.extract(path) }
      .to raise_error(described_class::InstallError, /invalid archive .*broken\.zip/)
  end

  def write_zip(path, entries)
    Zip::File.open(path, create: true) do |zip|
      entries.each do |name, contents|
        zip.get_output_stream(name) { |stream| stream.write(contents) }
      end
    end
  end
end
