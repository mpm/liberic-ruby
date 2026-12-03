require 'liberic/core'

# Requiring 'liberic' loads and initializes ERiC immediately, using ERIC_HOME
# (or ERIC_HOME_40). Require 'liberic/core' and call Liberic.boot! to choose
# the time and the ERiC options yourself.
Liberic.boot! unless Liberic.booted?
