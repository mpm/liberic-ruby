require 'liberic/sdk/configuration'
require 'liberic/sdk/fehlercodes'
require 'liberic/sdk/types'
require 'liberic/sdk/def'

module Liberic
  module SDK
    # Liberic::SDK::API loads the ERiC library and is defined by Liberic.boot!
    # (which <tt>require 'liberic'</tt> calls).
    def self.const_missing(name)
      return super unless name == :API

      raise Liberic::InitializationError.new('ERiC is not loaded yet; call Liberic.boot! first')
    end
  end
end
