# Liberic

Liberic is a ruby wrapper for ERiC, a C library to interact with German
Tax Authority's ELSTER service.

## Documentation

This README can only give a brief overview. You can look up the complete
[documentation on RubyDoc.info](http://www.rubydoc.info/github/mpm/liberic-ruby).

## Installation

Add this line to your application's Gemfile:

```ruby
gem 'liberic'
```

And then execute:

    $ bundle

Or install it yourself (not possible yet) as:

    $ gem install liberic

The ERiC library files are not distributed with this gem. On Linux x86-64,
download and install the SDK and its documentation with:

```sh
bundle exec rake eric:install
```

In an application, load the task in your `Rakefile` and add rubyzip (3.4 or
newer; older versions are vulnerable to path traversal) to your `Gemfile`.
rubyzip is only needed by the installer, not at runtime:

```ruby
# Gemfile
gem 'rubyzip', '>= 3.4', require: false

# Rakefile
require 'liberic/tasks'
```

Without rubyzip the task stops with `rubyzip is required; add gem "rubyzip",
">= 3.4" to your Gemfile ...`. The SDK is installed below the current
directory (the directory of the `Rakefile`). To choose another location, pass
it as an argument or set `ERIC_INSTALL_ROOT`:

```sh
bundle exec rake "eric:install[/opt/myapp]"
ERIC_INSTALL_ROOT=/opt/myapp bundle exec rake eric:install
```

The installer is also available as a class, without Rake. It is not loaded
by `require 'liberic'`:

```ruby
require 'liberic/eric_installer'
Liberic::EricInstaller.new(root: '/opt/myapp').install # => SDK home
```

This installs ERiC `43.5.4.0` by default. To select another full release,
run:

```sh
ERIC_VERSION=43.5.4.0 bundle exec rake eric:install
```

The task derives the ELSTER `eric_<major>` download directory from the version's
first component. It caches completed archives in `.eric/downloads/` and extracts
them below `.eric/`, producing this SDK home for the default version:

```text
.eric/ERiC-43.5.4.0/Linux-x86_64
```

Allow at least 1.5 GB of free disk space for roughly 680 MB of downloads and
their extracted contents. Downloads use temporary `.part` files, can be reused
on later runs, and are not included in the repository or packaged gem. The
installer supports only the official Linux x86-64 SDK.

After installation, set the version-independent `ERIC_HOME` variable in the
shell where Liberic will run:

```sh
export ERIC_HOME="$PWD/.eric/ERiC-43.5.4.0/Linux-x86_64"
```

The install task prints the exact command for the selected version. A Rake
process cannot permanently change the environment of its parent shell, so you
must run the command yourself or add it to your shell configuration.

For a manual or shared installation, obtain ERiC from the
[ELSTER Entwicklerbereich](https://www.elster.de/elsterweb/entwickler/infoseite/eric),
which requires developer credentials. You can also browse the public
[ELSTER developer information](https://www.elster.de/elsterweb/infoseite/entwickler).
Follow the official installation instructions and extract the SDK to a location
of your choice. It should contain at least these folders:

```
bin/
include/
lib/
```

Set `ERIC_HOME` to that folder or the gem will not find the library files.
For compatibility with existing applications, `ERIC_HOME_40` remains a
fallback when `ERIC_HOME` is not set.

For example:

```sh
export ERIC_HOME=/opt/ERiC-43.5.4.0/Linux-x86_64
```

`require 'liberic'` loads and initializes ERiC immediately and raises a
`Liberic::InitializationError` if neither environment variable is set.

### Controlling initialization

ERiC's API is not thread safe, and applications often do not want to load it
in every process (for example in a web server, or when running rake while
building a Docker image). Require `liberic/core` instead, which loads the Ruby
code without loading or initializing ERiC, and call `Liberic.boot!` when and
where ERiC is needed:

```ruby
# Gemfile
gem 'liberic', require: 'liberic/core'

# In the process that talks to ERiC
Liberic.boot!(
  eric_home: '/opt/ERiC-43.5.4.0/Linux-x86_64', # default: ERIC_HOME, then ERIC_HOME_40
  log_path: 'log/eric',                         # directory for eric.log, default: system temp directory
  plugin_path: nil                              # default: ERiC's lib directory
)
```

ERiC can be initialized once per process; a second `Liberic.boot!` raises
`Liberic::InitializationError`. `Liberic.booted?` tells whether it happened.
A later `require 'liberic'` does not initialize ERiC again.

If initialization fails after the native library has loaded, you can retry
with corrected options and the same `eric_home`. Changing the SDK home then
raises `Liberic::InitializationError`; use a new process to load another SDK.
A failed library load allows retrying with a different SDK home.

### Additional steps on OS X

The following OS X specific information dates back to the first version of this
library (from 2016). Might be outdated or incorrect by now.

On *Mac OS X* you need to process the libraries to fix the interal paths
(credits to @deviantbits):

```
libs=`ls $ERIC_HOME/lib/*.dylib`
plugins=`ls $ERIC_HOME/lib/plugins2/*.dylib`

for target in $libs
do
  for lib in $libs
  do
    install_name_tool -change "@rpath/"`basename $lib` "$ERIC_HOME/lib/"`basename $lib` $target
  done

  for plugin in $plugins
  do
    install_name_tool -change "@rpath/plugins2/"`basename $plugin` "$ERIC_HOME/lib/plugins2/"`basename $plugin` $target
  done
done

for target in $plugins
do
  for lib in $libs
  do
    install_name_tool -change "@rpath/"`basename $lib` "$ERIC_HOME/lib/"`basename $lib` $target
  done
done
```

Check your settings by running:

```sh
$ ls $ERIC_HOME/lib/libericapi.*
```
This should list you one file with an operating system dependend suffix.

## Usage

The gem exposes an interface to ERiC's native functions inside the
`Liberic::SDK::API` namespace.

Function names have been converted from camel case and stripped of the
'Eric' prefix, otherwise the original (German) names have been kept.

For example:

```c
EricSystemCheck();
```
is in Ruby:

```ruby
Liberic::SDK::API.system_check
```

`Liberic::Process` (validating, printing and submitting tax filings),
`Liberic::Certificate` and `Liberic.config` wrap the most common parts of
ERiC in Ruby.

## Examples

The following script will load an example tax filing (from the SDK) to
validate it with ERiC.

```ruby
require 'liberic'

# Use a convenience wrapper that deals with creating a buffer for the
# native function's results. This will also raise a Ruby exception if
# the native function returns anything else then 0 (= OK).
version_info = Liberic::Helpers::Invocation.with_result_buffer do |handle|

  # Call ERiC function EricVersion()
  Liberic::SDK::API::version(handle)
end

# version info contains XML with all ERiC libraries and their versions.
puts version_info

# Read the example income tax filing for 2020 that comes with the SDK.
tax_filing = File.read(File.expand_path('Beispiel/ericdemo-java/ESt_2020.xml', Liberic.eric_home), encoding: 'UTF-8')

# ERiC 43 refuses the SDK's test manufacturer ID 74931, even for test cases
# (ERIC_IO_TESTHERSTELLERID_GESPERRT). Use your own ELSTER manufacturer ID.
tax_filing = tax_filing.sub(%r{<HerstellerID>\d+}, "<HerstellerID>#{ENV.fetch('ERIC_HERSTELLER_ID')}")

# Liberic::Process is a high level wrapper around ERiC's EricBearbeiteVorgang() function.
submission = Liberic::Process.new(tax_filing, 'ESt_2020')

# Check for validity of the XML schema. Raises Liberic::Helpers::Invocation::Error
# with the ERiC error text in #buffer if the XML does not match the schema.
submission.check

# Submit tax filing for a dry run (validity of the fields will be checked).
result = submission.execute

if result.ok?
  puts 'The tax filing is valid.'
else
  # result.code is ERiC's return code, result.error its name, for example
  # ERIC_GLOBAL_PRUEF_FEHLER. result[:result] contains XML with a list of
  # offending fields, if ERiC returned one. Try editing the example file to see
  # this in action - for example change the year of birth to a future year.
  puts "#{result.error} (#{result.code})"
  puts result[:result]
end
```

`execute` returns a `Liberic::Process::Result`. It is a Hash with the keys
`:result` (ERiC's result buffer) and `:server_result` (the server's response
when sending), as in earlier versions, and adds `code`, `error` and `ok?`.
**An empty `:result` does not mean success**: ERiC reports many errors only
through the return code. Use `execute!` to raise a
`Liberic::Process::ProcessingError` (with `code`, `error` and `result`)
instead.

`action: :validate_with_hints` returns ERiC's hints (`<Hinweis>` elements)
together with the errors. When ERiC finds hints but no errors, it returns
`ERIC_GLOBAL_HINWEISE`; `ok?` is `true` then and `hints?` tells that
`:result` lists hints.

```ruby
result = submission.execute(action: :validate_with_hints)
result.ok?    # => true
result.hints? # => true
```

To create a PDF, pass the file name; ERiC has no default directory for PDFs.
With `pdf: :memory` ERiC does not write a file, and the PDFs are in
`Result#pdfs`, keyed by ERiC's name for each PDF (the data block's
Nutzdatenticket, or `Uebertragungsprotokoll`):

```ruby
result = submission.execute(action: :print, filename: '/tmp/est_2020.pdf')

result = submission.execute(action: :print, pdf: :memory)
result.pdfs # => {"adfjasldkfuweor456asvs" => "%PDF-1.4..."}
```

`examples/est_2020.rb` validates and prints the SDK's example filing.

### Certificates

`Liberic::Certificate` opens a certificate (for example the
Portal-Zertifikat) from a file, or from memory without writing it to disk:

```ruby
certificate = Liberic::Certificate.new('cert.pfx', pin)
certificate = Liberic::Certificate.from_bytes(pkcs12_bytes, pin)

certificate.encryption_params do |params|
  submission.execute!(action: :submit, encryption: params)
end
certificate.release_handle!
```

`encryption_params` with a block overwrites the native copy of the PIN after
the block; `from_bytes` does the same with its copies of the container and
the PIN. The PIN you pass is still a Ruby String, which Ruby cannot wipe
reliably.

### Datenabholung

The calls of a Datenabholung (request, retrieval and acknowledgement) are
bundled by an `EricTransferHandle`. Create a
`Liberic::Process::TransferHandle` and pass it to each of these calls with
`transfer_handle:`. Without that option `execute` passes NULL, as ERiC
requires for all other use cases.

### ERiC's behavior

Measured with ERiC 43.5.4.0:

- `ERIC_PRUEFE_HINWEISE` alone skips the validation: it returns hints, but no
  errors, even for invalid data. `:validate_with_hints` combines it with
  `ERIC_VALIDIERE`, which returns both in one call.
- `execute` reports invalid values and unknown elements as
  `<FehlerRegelpruefung>` with a field and a text (rule `formalePruefung`).
  `check` (`EricCheckXML`) reports schema errors with line and column, one
  `EC(<code>): ...` line per error, in `Invocation::Error#buffer`.
- Characters outside Unicode's Basic Multilingual Plane, such as emoji, make
  ERiC return `ERIC_IO_UNGUELTIGE_UTF8_SEQUENZ`, even though they are valid
  UTF-8. Neither `execute` nor `check` names the field. Remove or replace
  them before calling ERiC.
- The footer (`:footer`) can have at most 30 characters, otherwise ERiC
  returns `ERIC_PRINT_FUSSTEXT_ZU_LANG`. Liberic passes it in UTF-8. German
  umlauts, ß and € are accepted; other characters, such as Chinese characters
  or emoji, make ERiC return `ERIC_IO_UNGUELTIGE_ZEICHEN_IN_PARAMETER`.
- An action that prints needs `:filename` or `pdf: :memory`; without either,
  ERiC returns `ERIC_GLOBAL_NULL_PARAMETER`.
- ERiC 43 rejects the SDK's test manufacturer ID 74931, even for test cases
  (`ERIC_IO_TESTHERSTELLERID_GESPERRT`).

## Configuration

`Liberic.config` reads and writes ERiC settings, either by their German name
or through English accessors:

```ruby
Liberic.config['validieren.fehler_max'] # => 20
Liberic.config.validation_error_limit = 30
Liberic.config.logger = Logger.new($stdout)
```

The accessors are `allow_test_id`, `detailed_logs`, `connect_timeout`,
`response_timeout`, `validation_error_limit`, `validation_hint_limit`,
`network` (`transfer.netz`), `test_date`, and `proxy_host`, `proxy_port`,
`proxy_username`, `proxy_password`, `proxy_auth`.

ERiC 43 no longer has the settings behind `eric_home`, `log_path`,
`data_path` and `online`. These accessors raise
`Liberic::Config::UnsupportedSettingError` with the replacement:
`Liberic.eric_home`, `Liberic.boot!(log_path: ...)`, the `:filename` option of
`Process#execute`, and `network` (`'ndb'` for the Netz des Bundes).

## Features

Liberic is used in production to validate, print and submit tax filings
via `Liberic::Process`, which covers the majority of use cases.
`Liberic::Certificate` opens certificates for authenticated submission and
for retrieving data.

Liberic does not wrap every ERiC function in Ruby. Not yet supported are
ERiC's multithreading API (`EricMt*`) and parsing ERiC's responses into Ruby
objects. For everything else, refer to `Liberic::SDK::API` and the official
docs.

## Bugs

This library is used in production for submitting tax filings. Not all
of the methods implemented in `Liberic::SDK::API` have been tested
though, so the data types defined there might be wrong.

Please consider this if you encounter problems and are looking for bugs
in your code.

Pull requests, improvements and examples are welcome, we are all in this
together :)

## Development

After checking out the repo, run `bin/setup` to install dependencies. Then, run `rake spec` to run the tests. You can also run `bin/console` for an interactive prompt that will allow you to experiment.

Specs that need ERiC run against the SDK in `ERIC_HOME` or `.eric/` (install
it with `bundle exec rake eric:install`) and are skipped without it. Specs
that call `EricBearbeiteVorgang` also need a real ELSTER manufacturer ID,
because ERiC 43 blocks the SDK's test ID:

```sh
ERIC_HERSTELLER_ID=<your id> bundle exec rspec
```

Never commit the manufacturer ID to code, fixtures or commit messages.

The `.devcontainer` setup provides Ruby 3.3.0, Claude Code, Codex, and OpenCode, with the agents' installations and state shared with the host. Start it with `dworm up -d`, then run commands with `dworm exec -- <command>`. Container creation installs the agents and runs `bundle install`.

After upgrading an existing setup, run `dworm rebuild` to apply the new mounts and environment; this recreates the container and discards files stored only inside it. To check the selected agents and repair their command links later, run:

```sh
dworm exec -- .devcontainer/scripts/install-ai-tools.sh
```

The configuration is generated by projectsetup. Use `projectsetup upgrade --ai claude,codex,opencode` to refresh it, followed by `projectsetup check`.

To install this gem onto your local machine, run `bundle exec rake install`. To release a new version, update the version number in `version.rb`, and then run `bundle exec rake release`, which will create a git tag for the version, push git commits and tags, and push the `.gem` file to [rubygems.org](https://rubygems.org).

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/mpm/liberic. This project is intended to be a safe, welcoming space for collaboration, and contributors are expected to adhere to the [Contributor Covenant](contributor-covenant.org) code of conduct.
