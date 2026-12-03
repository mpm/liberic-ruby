require "rake"
require "liberic/eric_installer"

# Rake tasks for applications that use Liberic. Load them in a Rakefile with
#
#   require "liberic/tasks"
#
# and install the ERiC SDK with
#
#   bundle exec rake eric:install                       # into ./.eric
#   bundle exec rake "eric:install[/opt/myapp]"         # into /opt/myapp/.eric
#   ERIC_INSTALL_ROOT=/opt/myapp bundle exec rake eric:install
#   ERIC_VERSION=43.5.4.0 bundle exec rake eric:install
#
# The task argument takes precedence over ERIC_INSTALL_ROOT; without either,
# the SDK is installed below the current directory (Rake's working directory
# is the directory of the Rakefile).
namespace :eric do
  desc "Download and install the ERiC Linux x86-64 SDK and documentation (into ROOT/.eric, default: current directory)"
  task :install, [:root] do |_task, args|
    root = args[:root] || ENV["ERIC_INSTALL_ROOT"] || Dir.pwd
    version = ENV.fetch("ERIC_VERSION", Liberic::EricInstaller::DEFAULT_VERSION)
    Liberic::EricInstaller.new(version: version, root: root).install
  rescue Liberic::EricInstaller::InstallError => error
    abort "eric:install failed: #{error.message}"
  end
end
