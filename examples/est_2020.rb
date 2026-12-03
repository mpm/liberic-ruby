#!/usr/bin/env ruby

# Validates the income tax example that comes with the ERiC SDK and creates
# its preview PDF. Run it with the SDK in ERIC_HOME and your ELSTER
# manufacturer ID (ERiC 43 blocks the SDK's test ID 74931):
#
#   ERIC_HOME=... ERIC_HERSTELLER_ID=... bundle exec ruby examples/est_2020.rb [output.pdf]

require "bundler/setup"
require "liberic"

tax_filing = File.read(File.expand_path("Beispiel/ericdemo-java/ESt_2020.xml", Liberic.eric_home), encoding: "UTF-8")
tax_filing = tax_filing.sub(%r{<HerstellerID>\d+}, "<HerstellerID>#{ENV.fetch('ERIC_HERSTELLER_ID')}")

submission = Liberic::Process.new(tax_filing, "ESt_2020")

# Schema check: raises Liberic::Helpers::Invocation::Error, with ERiC's
# error text in #buffer.
submission.check

# Validation with errors and hints in one call.
result = submission.execute(action: :validate_with_hints)
puts "validate: #{result.ok? ? 'ok' : "#{result.error} (#{result.code})"}#{' with hints' if result.hints?}"
puts result[:result] unless result[:result].empty?
exit 1 unless result.ok?

# Preview PDF ("*** ENTWURF ***"), kept in memory and written here.
result = submission.execute!(action: :print, pdf: :memory, footer: "Liberic example")
filename = ARGV.fetch(0, "est_2020.pdf")
File.binwrite(filename, result.pdfs.values.first)
puts "PDF written to #{filename}"

# To send the filing to ELSTER, use action: :submit (or :print_and_submit with
# :filename or pdf: :memory) and, for authenticated submission, encryption
# params from a Liberic::Certificate:
#
#   certificate = Liberic::Certificate.new("cert.pfx", pin)
#   certificate.encryption_params do |params|
#     submission.execute!(action: :submit, encryption: params)
#   end
