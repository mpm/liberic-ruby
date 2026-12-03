require "rake"
require "tmpdir"

RSpec.describe "rake eric:install" do
  before(:all) do
    Rake.application = Rake::Application.new
    load File.expand_path("../../lib/liberic/tasks.rb", __dir__)
  end

  after(:all) { Rake.application = Rake::Application.new }

  let(:task) { Rake::Task["eric:install"] }
  let(:installer) { instance_double(Liberic::EricInstaller, install: "/sdk") }

  around do |example|
    original = ENV.to_h.slice("ERIC_INSTALL_ROOT", "ERIC_VERSION")
    ENV.delete("ERIC_INSTALL_ROOT")
    ENV.delete("ERIC_VERSION")
    example.run
  ensure
    ENV.update(original)
    task.reenable
  end

  it "installs into the current directory by default" do
    expect(Liberic::EricInstaller).to receive(:new)
      .with(version: Liberic::EricInstaller::DEFAULT_VERSION, root: Dir.pwd).and_return(installer)
    task.invoke
  end

  it "uses ERIC_INSTALL_ROOT" do
    ENV["ERIC_INSTALL_ROOT"] = "/opt/app"
    expect(Liberic::EricInstaller).to receive(:new).with(hash_including(root: "/opt/app")).and_return(installer)
    task.invoke
  end

  it "prefers the task argument over ERIC_INSTALL_ROOT" do
    ENV["ERIC_INSTALL_ROOT"] = "/opt/app"
    expect(Liberic::EricInstaller).to receive(:new).with(hash_including(root: "/srv/other")).and_return(installer)
    task.invoke("/srv/other")
  end
end
