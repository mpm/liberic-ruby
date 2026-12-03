# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed

- Liberic loads on Ruby 4.0 with Bundler. `logger` is no longer a default gem
  since Ruby 4.0, so the gem now declares it as a dependency; `require 'liberic'`
  previously failed with a `LoadError`.
- `bundle install` in a checkout of the repository works with Bundler 4,
  which ships with Ruby 4.0. The gemspec no longer declares Bundler 2 as a
  development dependency.

### Changed

- The Gemfile no longer pins Ruby 3.3.0. The gem still requires Ruby 3.3 or
  newer and is tested on Ruby 3.3 and 4.0.

## [1.5.0]

Fixes found while integrating Liberic with ERiC 43 in a Rails application
([#14](https://github.com/mpm/liberic-ruby/issues/14)). All changes are
backwards compatible.

### Added

- `Process#execute` returns a `Liberic::Process::Result`: still a Hash with
  `:result` and `:server_result`, plus `code`, `error` and `ok?` with ERiC's
  return code.
- `Process#execute!` raises `Liberic::Process::ProcessingError` (with `code`,
  `error` and `result`) unless ERiC returns `ERIC_OK`.
- `Liberic::Helpers::Invocation.call_with_result_buffer`, which returns the
  return code together with the buffer content. `Invocation::Error` exposes
  `code`, `error` and `buffer`, so `Process#check` failures carry ERiC's
  schema error text.
- `require 'liberic/core'` and `Liberic.boot!(eric_home:, plugin_path:, log_path:)`
  to load the gem without initializing ERiC and to initialize it explicitly,
  including the `eric.log` directory. `require 'liberic'` still initializes
  ERiC immediately.
- Config accessors `validation_hint_limit` (`validieren.hinweise_max`),
  `network` (`transfer.netz`) and `test_date` (`test.datum`).
- `Liberic.config.log_file = true` keeps ERiC writing `eric.log` while
  Liberic's log callback is registered. It defaults to `false`, which stops
  `eric.log` once `Liberic.config` is used, as before.
- `require 'liberic/tasks'` provides `rake eric:install` to applications. The
  install root defaults to the current directory and can be set with a task
  argument or `ERIC_INSTALL_ROOT`.
- `Certificate#encryption_params` accepts a block and wipes the native PIN
  copy afterwards; `release_handle!` wipes the copies of all params it issued.
- `Process#execute` action `:validate_with_hints` (`ERIC_VALIDIERE` with
  `ERIC_PRUEFE_HINWEISE`) returns errors and hints in one call.
  `Result#hints?` reports `ERIC_GLOBAL_HINWEISE`, which counts as `ok?`.
- `Process#execute(pdf: :memory)` receives PDFs through ERiC's `pdfCallback`
  instead of a file; they are in `Result#pdfs`.
  `SDK::API.generate_pdf_callback` and `DruckParameter#set_pdf_callback` bind
  the callback.
- `Liberic::Certificate.from_bytes(pkcs12, pin)` opens a certificate from
  memory (`EricZertifikatOeffnenAusBytes`) and wipes its native copies of the
  container and the PIN afterwards.
- `Liberic::Process::TransferHandle` and the `:transfer_handle` option of
  `Process#execute` for the calls of a Datenabholung.
- The README describes ERiC 43 behavior that applications run into: hints,
  schema errors, characters outside the BMP, and the footer's limits.
- Specs for return codes, every Config accessor and the log callback against
  the installed SDK. Specs that call `EricBearbeiteVorgang` use
  `ERIC_HERSTELLER_ID` and are skipped without it.

### Changed

- `Liberic::EricInstaller` moved from `rakelib/eric.rake` to
  `lib/liberic/eric_installer.rb` (not loaded by `require 'liberic'`) and
  installs into the current directory by default.
- The installer requires rubyzip 3.4 or newer (older versions are vulnerable to
  path traversal) and uses the rubyzip 3 extraction API. The development
  dependency is now `rubyzip >= 3.4`.
- `require 'liberic/sdk'` no longer loads the ERiC library; `Liberic.boot!`
  does.
- `EricInitialisiere` failures raise `Liberic::InitializationError` instead of
  being ignored.
- `Process#execute` passes the print parameters only to actions that print
  (ERiC documents NULL for the others) and passes `:footer` to ERiC in UTF-8.
- The `:draft` option of `Process#execute` defaults to `false` for
  `:print_and_submit` and `:print_and_submit_auth`: ERiC prints sent filings
  only as final documents and rejects a preview before sending.
- `examples/est_2020.rb` replaces `examples/submit_ekst.rb` and
  `examples/steuersatz.xml` (ESt 2011 with the blocked test manufacturer ID
  74931). It uses the SDK's example filing and `ERIC_HERSTELLER_ID`.
- Reorganized the README around requirements, installation and usage for
  ERiC 43. Removed the unverified 2016 macOS library-rewriting workaround
  and obsolete setup notes; clarified logging and the GitHub release workflow.
  Development and release instructions moved to `CONTRIBUTING.md`.
- The gem packages only the library, the example, README, changelog and
  license (no longer the repository's CI and container files). The gemspec
  links to the changelog, API documentation and issue tracker.
- The release workflow also creates a GitHub release for each version tag,
  with the version's changelog section as notes and the gem attached. It stops
  before publishing if `CHANGELOG.md` has no section for the version.

### Deprecated

- The `Process#execute` action `:print_and_submit_auth` is an alias of
  `:print_and_submit` and warns (category `:deprecated`). ERiC uses the same
  flags with and without authentication; `:encryption` decides.
- `Liberic.config.eric_home`, `log_path`, `data_path` and `online` refer to
  settings that ERiC 43 removed. They raise
  `Liberic::Config::UnsupportedSettingError` (a
  `Liberic::Helpers::Invocation::Error`, as before) with the replacement
  instead of ERiC's `ERIC_GLOBAL_EINSTELLUNG_NAME_UNGUELTIG`.

### Fixed

- Failed boot attempts no longer leave stale SDK home constants. Once the
  native API has loaded, initialization retries must use the same SDK home.
- Certificates track encryption parameters weakly, so discarded structs and
  their native PIN copies can be collected while the certificate stays open.
- `Process#execute` discarded ERiC's return code, so failures such as
  `ERIC_IO_TESTHERSTELLERID_GESPERRT` looked like success.
- `Process#execute` passed a transfer handle when sending, although ERiC
  requires NULL outside a Datenabholung.
- Strings passed to ERiC in structs (PDF file name, footer, PIN) could be freed
  by the garbage collector before ERiC read them.
- The log callback registered by `Liberic.config` could be freed by the garbage
  collector while ERiC still called it, which crashed the process.
- `PinFeatures#no_pin` was always `false`.
- Result buffers are released when the block raises.
- The documentation claimed PDFs are written to `data_path` without
  `:filename`; ERiC 43 requires a file name whenever it prints.
- `Process#execute(action: :print_and_submit)` sent the filing without
  creating a PDF: it passed `ERIC_SENDE` without `ERIC_DRUCKE`, and ERiC
  43.5.4.0 ignores the print parameters then. It now passes
  `ERIC_VALIDIERE | ERIC_SENDE | ERIC_DRUCKE`, as the ERiC developer handbook
  requires for sending and printing.
- The README and the `Liberic.boot!` and `Config` documentation now state
  that ERiC stops writing `eric.log` once `Liberic.config` is used, unless
  `Liberic.config.log_file` is `true`.

## [1.4.1]

### Changed

- Require Ruby 3.3 or newer and update gem dependencies.

## [1.4.0]

Support for ERIC 43.5.4.0.

### Added

- ERIC 43 error codes and installed-SDK compatibility coverage.
- A reusable prompt for future ERIC SDK upgrades.

### Changed

- Updated the version-4 print parameter layout for PDF callbacks.
- Updated the SDK installer for ELSTER's current download paths and artifacts.

## [1.3.0]

Support for ERIC 40.

### Deprecated

These features were removed from the ERIC SDK.

- `abrufCode` in `encryption_params`
- `cover_page` (`ersteSeite`) in `print_params`

## [1.2.0]

Add support to sign a submission with a POZ (Portalzertifikat)

Usage:

```ruby
# Uses the example Einkommensteuer & Zertifikat that comes with the ERIC SDK
tax_filing = File.read(File.expand_path('Beispiel/ericdemo-java/ESt_2020.xml', Liberic.eric_home))
cert_path = File.expand_path('Beispiel/ericdemo-java/test-softidnr-pse.pfx', Liberic.eric_home)
cert = Liberic::Certificate.new(cert_path, '123456')

submission = Liberic::Process.new(tax_filing, 'ESt_2020')
result = submission.execute({action: :submit, encryption: cert.encryption_params})
cert.release_handle!
```

### Added

- Added `Liberic::Certificate` class

## [1.1.0]

Eric now requires a call to an initialization function. This happens
when the gem is required. However, this is possibly not thread safe
(no research was done on this).

In a single thread context, the gem should be backwards compatible.

Names of the error codes (see `Liberic::SDK::Fehlercodes`) have been
updated according to the constant names used in `eric_fehlercodes.h`
from the ERiC sources from ERIC 39.

So technically this update is not 100% backwards compatible. However, I
find a bump to 2.0.0 excessive for this release.

### Added

- Updated documentation and added a changelog.
- Added `Liberic::SDK::hole_zertifikat_eigenschaften`
- Added `Liberic::SDK::initialisiere` and `Liberic::SDK::beende`

### Changed

- Updated dependencies of this gem. Since it has been a couple of years
  since the last update, minimum required versions haven't been tested.
  The gem probably also works with Ruby 2.x and older versions of ffi
  and nokogiri.
- Updated API for ERIC 39 (2023).
  image that will render properly (although in English for all languages)

## [1.0.2] - Prior 2024

This gem was originally developed for a company that became later
wundertax. A [fork of the gem](https://github.com/wundertax/liberic-ruby)
was maintained by them for a while but has been archived in 2019.

Development of [the original version](https://github.com/mpm/liberic-ruby) of
this gem (where this changelog belongs to) was picked up by me in 2024
for a different project.
