# Liberic

Liberic is a Ruby wrapper for ERiC (ELSTER Rich Client), the native library
for validating, printing and submitting tax filings to Germany's tax
authorities through ELSTER.

Most applications need only `Liberic::Process`, `Liberic::Certificate` and
`Liberic.config`; `Liberic::SDK::API` exposes the native functions directly.

## Requirements

- Ruby 3.3 or newer.
- ERiC **43.5.4.0**. The SDK is not included in the gem; on Linux x86-64,
  `bundle exec rake eric:install` downloads and installs it automatically.
- Your own ELSTER manufacturer ID (Hersteller-ID) for processing filings,
  including the SDK's examples. The test manufacturer ID `74931` used in
  older examples is blocked and no longer works.

The bundled SDK installer and SDK integration specs target **Linux x86-64**.
For macOS or other platforms, install the matching SDK manually and follow
the platform instructions in its `ERiC-Entwicklerhandbuch.pdf`. Ruby and the
native SDK must use matching architectures. macOS setup has not been
verified for this release.

See the [ELSTER developer information](https://www.elster.de/elsterweb/infoseite/entwickler)
for registration and manufacturer IDs.

## Installation

Add Liberic to your application's `Gemfile`:

```ruby
gem 'liberic', require: 'liberic/core'
```

Then run `bundle install`. Loading `liberic/core` lets the application start
without loading ERiC; initialize it explicitly in the process that needs it
(see [Initialization](#initialization)).

### Install the SDK on Linux x86-64

The `eric:install` task downloads the SDK and documentation directly from
ELSTER's public download server. No developer login is needed for this
download; a manufacturer ID is still required to process filings.

To use the installer from an application, add rubyzip to its `Gemfile` and
load the task in its `Rakefile`:

```ruby
# Gemfile — only needed for SDK installation, not at runtime
gem 'rubyzip', '>= 3.4', require: false

# Rakefile
require 'liberic/tasks'
```

Run `bundle install`, then:

```sh
bundle exec rake eric:install
export ERIC_HOME="$PWD/.eric/ERiC-43.5.4.0/Linux-x86_64"
```

The task installs ERiC 43.5.4.0 and its documentation below `.eric/` in
the directory of the `Rakefile`. Allow at least 1.5 GB of free disk space
for the archives and extracted files. Completed downloads are cached in
`.eric/downloads/` for reuse.

The task prints the exact `export` command for the installed SDK. Run it in
the shell where Liberic will run, or configure `ERIC_HOME` in your deployment
environment; the task cannot change its parent shell's environment.

To choose another installation root, pass a task argument or set
`ERIC_INSTALL_ROOT`:

```sh
bundle exec rake "eric:install[/opt/myapp]"
ERIC_INSTALL_ROOT=/opt/myapp bundle exec rake eric:install
```

The installer can also be used without Rake:

```ruby
require 'liberic/eric_installer'
Liberic::EricInstaller.new(root: '/opt/myapp').install # => SDK home
```

### Use an existing or manually installed SDK

To install the SDK manually, download it through the
[ELSTER developer area](https://www.elster.de/elsterweb/entwickler/infoseite/eric)
(developer credentials required) and follow its installation instructions.
For a manual or existing installation, set `ERIC_HOME` to the platform
directory containing `bin/`, `include/` and `lib/`:

```sh
export ERIC_HOME=/opt/ERiC-43.5.4.0/Linux-x86_64
```

The older `ERIC_HOME_40` variable remains a fallback when `ERIC_HOME` is
not set.

## Initialization

Load the Ruby code, then boot ERiC in the process that will use it:

```ruby
require 'liberic/core'

Liberic.boot! # uses ERIC_HOME
```

You can alternatively pass the SDK location, log directory and plugin
directory explicitly:

```ruby
Liberic.boot!(
  eric_home: '/opt/ERiC-43.5.4.0/Linux-x86_64',
  log_path: 'log/eric', # existing directory for eric.log; default: system temp directory
  plugin_path: nil     # default: ERiC's lib directory
)
```

ERiC stops writing `eric.log` as soon as `Liberic.config` is used, including
reading or changing a setting, unless you set `Liberic.config.log_file = true`;
see [Configuration and logging](#configuration-and-logging).

ERiC can be initialized only once per process; a second `Liberic.boot!`
raises `Liberic::InitializationError`. `Liberic.booted?`
reports whether initialization succeeded. ERiC's single-threading API is
not thread safe; serialize calls within each process.

For compatibility, `require 'liberic'` still loads and initializes ERiC
immediately, unless already booted. It raises `Liberic::InitializationError`
if `ERIC_HOME` is not set. Use `liberic/core` to avoid
initialization in web processes or build tasks that do not need ERiC.

If `boot!` fails because the library cannot be loaded, you can retry with
another `eric_home`. If it fails later, during initialization, you can only
retry with the same `eric_home`; switching to a different SDK needs a new
process.

## Usage

### Validate a filing

This example uses the **2020 test filing** shipped with the SDK to
demonstrate the API. Set `ERIC_HOME` and `ERIC_HERSTELLER_ID` before running
it. For real filings, supply the XML and matching data type for the relevant
tax year.

```ruby
require 'liberic/core'
Liberic.boot!

tax_filing = File.read(
  File.join(Liberic.eric_home, 'Beispiel/ericdemo-java/ESt_2020.xml'),
  encoding: 'UTF-8'
)
tax_filing = tax_filing.sub(
  %r{<HerstellerID>\d+},
  "<HerstellerID>#{ENV.fetch('ERIC_HERSTELLER_ID')}"
)

submission = Liberic::Process.new(tax_filing, 'ESt_2020')
result = submission.execute # local validation; does not send the filing

if result.ok?
  puts 'The tax filing is valid.'
else
  puts "#{result.error} (#{result.code})"
  puts result[:result]
end
```

`execute` returns a `Liberic::Process::Result`, a Hash with `:result`
(ERiC's result XML) and `:server_result` (the server response when sending),
plus `code`, `error` and `ok?`. **An empty `:result` does not mean success**:
always check `ok?`.

Use `execute!` to raise `Liberic::Process::ProcessingError` on failure;
the exception exposes `code`, `error` and `result`.

For a separate XML schema check, call `submission.check`. It raises
`Liberic::Helpers::Invocation::Error` on failure, with ERiC's schema error
text in `buffer`. This check is optional; `execute` also checks the XML.

### Actions and hints

Pass `action:` to `execute` or `execute!`:

| Action | Behavior |
| --- | --- |
| `:validate` (default) | Validate locally. |
| `:validate_with_hints` | Validate locally and include hints. |
| `:print` | Create a preview PDF locally. |
| `:submit` | Send the filing to ELSTER. |
| `:print_and_submit` | Send the filing and create the PDF of the sent filing. |

Whether a submission is authenticated depends on `encryption:`, not on the
action. `:print_and_submit_auth` is a deprecated alias of `:print_and_submit`.

When validation finds hints but no errors, ERiC returns
`ERIC_GLOBAL_HINWEISE`, which counts as success. `hints?` identifies this
return code; the `<Hinweis>` elements are in `:result`:

```ruby
result = submission.execute(action: :validate_with_hints)
puts result[:result] if result.hints?
```

### Create PDFs

An action that prints needs a file name or `pdf: :memory`; ERiC has no
default output directory. Relative file names use the working directory.

```ruby
submission.execute!(action: :print, filename: '/tmp/est_2020.pdf')

result = submission.execute!(action: :print, pdf: :memory)
result.pdfs # => {"<Nutzdatenticket>" => "%PDF-1.4..."}
```

`Result#pdfs` maps ERiC's PDF names (the data block's Nutzdatenticket, or
`Uebertragungsprotokoll`) to binary strings. Pass either `filename:` or
`pdf: :memory`. Printing also accepts `footer:`, `duplex:` and `draft:`.
For `:print`, `draft` defaults to `true` (a preview marked `*** ENTWURF ***`);
ERiC 43 prints locally only as a preview. For `:print_and_submit` it
defaults to `false`: ERiC rejects `draft: true` there with
`ERIC_GLOBAL_UNGUELTIGER_PARAMETER`, before sending. A missing file name or
`pdf: :memory` is also rejected before sending.

A runnable example that validates and prints the SDK filing is included in
[examples/est_2020.rb](examples/est_2020.rb):

```sh
# With ERIC_HOME and ERIC_HERSTELLER_ID set:
bundle exec ruby examples/est_2020.rb /tmp/est_2020.pdf
```

### Certificates and authenticated submission

Open a certificate from a file, or use
`Liberic::Certificate.from_bytes(pkcs12_bytes, pin)` for a password-protected
PKCS#12 container in memory:

```ruby
certificate = Liberic::Certificate.new('cert.pfx', pin)
begin
  certificate.encryption_params do |params|
    submission.execute!(action: :submit, encryption: params)
  end
ensure
  certificate.release_handle!
end
```

When given a block, `encryption_params` wipes the native copy of the PIN
after the block returns; `from_bytes` wipes its temporary native copies of
the container and PIN.
The original Ruby strings cannot be wiped reliably.

### Datenabholung

A Datenabholung's request, retrieval and acknowledgement calls share an
`EricTransferHandle`. Create one `Liberic::Process::TransferHandle` per
Datenabholung and pass it to each call with `transfer_handle:`:

```ruby
handle = Liberic::Process::TransferHandle.new
Liberic::Process.new(request_xml, type)
  .execute!(action: :submit, encryption: params, transfer_handle: handle)
Liberic::Process.new(retrieval_xml, type)
  .execute!(action: :submit, encryption: params, transfer_handle: handle)
```

Leave `transfer_handle:` out for all other calls.

## Configuration and logging

`Liberic.config` reads and writes ERiC settings by German name or English
accessor, after initialization:

```ruby
require 'logger'

Liberic.config.validation_error_limit = 30
Liberic.config['validieren.fehler_max'] # => 30
Liberic.config.logger = Logger.new($stdout)
```

The first use of `Liberic.config`, including reading or changing a setting,
registers a Ruby log callback. From then on ERiC no longer writes `eric.log`
(to the `log_path` passed to `Liberic.boot!`) for the rest of the process.
Its log messages go only to `Liberic.config.logger`, and are discarded while
no logger is assigned. If your application uses `Liberic.config`, assign a
logger or keep the log file right after `Liberic.boot!`, so that no messages
are lost:

```ruby
Liberic.boot!(log_path: 'log/eric')
Liberic.config.log_file = true # keep writing eric.log, also with a logger
```

The accessors are `allow_test_id`, `detailed_logs`, `connect_timeout`,
`response_timeout`, `validation_error_limit`, `validation_hint_limit`,
`network` (`transfer.netz`), `test_date`, and `proxy_host`, `proxy_port`,
`proxy_username`, `proxy_password`, `proxy_auth`.

ERiC 43 removed the settings behind these older accessors; they raise
`Liberic::Config::UnsupportedSettingError`:

| Removed accessor | Replacement |
| --- | --- |
| `Liberic.config.eric_home` | `Liberic.eric_home` |
| `Liberic.config.log_path` | `Liberic.boot!(log_path: ...)`; read with `Liberic.log_path` |
| `Liberic.config.data_path` | `filename:` on `Process#execute` |
| `Liberic.config.online` | `Liberic.config.network` (`'ndb'` for the Netz des Bundes) |

## ERiC 43 behavior and limitations

Observed with ERiC 43.5.4.0:

- The native `ERIC_PRUEFE_HINWEISE` flag alone skips validation. Liberic's
  `:validate_with_hints` combines it with `ERIC_VALIDIERE` to return both
  errors and hints.
- `execute` reports invalid values and unknown elements as
  `<FehlerRegelpruefung>` with a field and text (rule `formalePruefung`).
  `check` (`EricCheckXML`) reports schema errors with line and column, one
  `EC(<code>): ...` line per error, in `Invocation::Error#buffer`.
- Characters outside Unicode's Basic Multilingual Plane, such as emoji,
  cause `ERIC_IO_UNGUELTIGE_UTF8_SEQUENZ` even when the XML is valid UTF-8.
  Neither `execute` nor `check` identifies the field.
- PDF footers have a maximum of 30 characters
  (`ERIC_PRINT_FUSSTEXT_ZU_LANG` otherwise). German umlauts, ß and € work;
  characters such as Chinese characters or emoji cause
  `ERIC_IO_UNGUELTIGE_ZEICHEN_IN_PARAMETER`. Liberic passes footers in UTF-8.

Liberic does not bind every native function, including ERiC's
multithreading API (`EricMt*`), and does not parse all response XML into Ruby
objects. For other use cases, check `Liberic::SDK::API` and the official
SDK documentation. Integration coverage is concentrated on the common
wrappers; not every native binding has been exercised.

Native function names use snake case without the `Eric` prefix; German
names are otherwise retained. For example, `EricSystemCheck()` is exposed
as `Liberic::SDK::API.system_check`. Functions returning buffers can use
the invocation helper, which releases the buffer and raises on ERiC errors:

```ruby
version_xml = Liberic::Helpers::Invocation.with_result_buffer do |handle|
  Liberic::SDK::API.version(handle)
end
```

## Documentation and contributing

- [Changelog](CHANGELOG.md) for release notes and upgrade information.
- [Ruby API documentation](https://www.rubydoc.info/github/mpm/liberic-ruby).
- The SDK's `Dokumentation/ERiC-Entwicklerhandbuch.pdf` and
  `Dokumentation/API-Referenz/HTML/` for ERiC setup, settings and native APIs.
- [GitHub issues](https://github.com/mpm/liberic-ruby/issues) for bug reports.
- [CONTRIBUTING.md](CONTRIBUTING.md) for running the specs, upgrading the SDK
  and releasing.

Liberic is available under the [MIT license](LICENSE).
