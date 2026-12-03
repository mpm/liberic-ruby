require 'ffi'
require 'nokogiri'
require 'logger'
require 'liberic/version'
require 'liberic/boot'
require 'liberic/certificate'
require 'liberic/helpers'
require 'liberic/response'
require 'liberic/sdk'
require 'liberic/process'
require 'liberic/config'

# Loads Liberic without loading or initializing ERiC. Call Liberic.boot!
# before using any other part of the library:
#
#   require 'liberic/core'
#   Liberic.boot!(eric_home: '/opt/ERiC-43.5.4.0/Linux-x86_64', log_path: 'log')
#
# <tt>require 'liberic'</tt> does both in one step.
module Liberic
  def config
    @config ||= Config.new
  end
end
