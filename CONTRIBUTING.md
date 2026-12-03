# Contributing to Liberic

Bug reports go to [GitHub issues](https://github.com/mpm/liberic-ruby/issues),
contributions to [pull requests](https://github.com/mpm/liberic-ruby/pulls).
Contributors are expected to follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Setup

The repository pins Ruby 3.3.0 in `.tool-versions`. Install dependencies and
run the specs:

```sh
bin/setup
bundle exec rake spec
```

SDK specs use `ERIC_HOME` or the default `.eric/` installation and are
skipped without it. Install the SDK with `bundle exec rake eric:install`.
Processing specs also need `ERIC_HERSTELLER_ID` set to your real manufacturer
ID and are skipped without it. Keep the ID out of code, fixtures and commits.
With `ERIC_SEND_SPECS=1` as well, specs send the SDK example to ELSTER as a
test case (Testmerker 700000004, Testfinanzamt 9198, the SDK's test
certificate); this needs network access.

`bin/console` opens an interactive prompt and requires `ERIC_HOME` to be set.

## Continuous integration

The [CI workflow](.github/workflows/ci.yml) runs the specs on pushes to
`master` and on pull requests, on the oldest supported Ruby (3.3) and the
current release (4.0). It installs the ERiC SDK with `rake eric:install` and
caches it per ERiC version, so the SDK is downloaded again only when the
bindings target a new release (or after GitHub evicts an unused cache).

The processing specs read `ERIC_HERSTELLER_ID` from the repository secret of
the same name. Secrets are not passed to pull requests from forks or
Dependabot; these runs skip the processing specs. CI never sets
`ERIC_SEND_SPECS`, so nothing is sent to ELSTER.

The `.devcontainer/` folder is the maintainer's
([mpm](https://github.com/mpm)) personal setup. It depends on local tools and
coding agents configured on the host, so it will probably not work out of the
box for others.

## Upgrading the ERiC SDK

`ERIC_VERSION` makes the installer download another full SDK release, for
example `ERIC_VERSION=43.5.4.0 bundle exec rake eric:install`. The gem's
bindings still have to be updated for that release;
[ERIC_SDK_UPGRADE_PROMPT.md](ERIC_SDK_UPGRADE_PROMPT.md) describes the steps.

## Building and releasing

Use `bundle exec rake build` to build the gem, or `bundle exec rake install`
to install it locally.

For a release, update `lib/liberic/version.rb` and add a `## [x.y.z]` section
to [CHANGELOG.md](CHANGELOG.md), merge the changes into `master`, and push a
matching `v*` tag on `master` (for example `v1.5.0`). The
[release workflow](.github/workflows/release.yml) checks that the tag matches
the version and that the changelog has a section for it, publishes the gem to
RubyGems.org, and creates a GitHub release with that changelog section as its
notes and the built gem attached.
