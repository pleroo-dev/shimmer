# Shimmer

A lightweight, POSIX-compliant shim and symlink manager for linking modular
package subtrees into standard destination prefixes (such as `${HOME}/.local`).

**[Read the full documentation ->](https://pleroo-dev.github.io/shimmer/)**
(Tutorial, How-to Guides, Reference, and Architecture Explanation)

## Why Shimmer

- **Pure POSIX `sh`, zero runtime dependencies**: Runs across `bash`, `dash`,
  `ksh`, `mksh`, `yash`, and `zsh` from a single bundled executable.
- **Safe relative symlinks**: Links `bin/` and `profile.d/` with predictable
  prefix/sequence ordering, collision fallback, and unmanaged-file preservation.
- **Tamper-evident shell startup**: Compiles an atomic `manifest.tsv` with
  integrity modes (`halt`, `skip`, `warn`, `auto-update`) and `timed`/`paused`
  startup telemetry.
- **Reproducible multi-shell sandbox**: Ships `dockerfile.sandbox` with
  built-in walkthroughs and read-only host mounts for bug reproduction.

## Installation

### From a GitHub Release

Download `bin/shimmer` and `SHA256SUMS` from the
[latest release](https://github.com/pleroo-dev/shimmer/releases/latest), verify
checksums, and install:

```sh
sha256sum -c SHA256SUMS
install -m 0755 \
  bin/shimmer \
  ~/.local/bin/shimmer
```

### Shell Startup (v2)

Add `profile-load` to your shell startup file:

```sh
# Bash 4+, Zsh, ksh93:
. <(~/.local/bin/shimmer profile-load)

# POSIX sh, dash, mksh, yash, macOS Bash 3.2:
eval "$(~/.local/bin/shimmer profile-load)"
```

> **Upgrading from v1?** Replace any `. ~/.local/profile.d/shimmer--load-manifest.sh`
> line with the snippet above. Self-hosted installs prune the old symlink on the
> next `shimmer apply`. Run `shimmer cksum` once if upgrading from a pre-v1
> sidecar manifest (`manifest.cksum`). `SHIMMER_INTEGRITY_MODE=auto-update` is
> retired in v2 (degrades to `warn` with a stderr notice).

### From Git (Self-Hosting)

```sh
git clone https://github.com/pleroo-dev/shimmer.git
./shimmer/bin/shimmer dir add ./shimmer
```

## Quick Usage

```sh
shimmer dir add ~/dotfiles sequence=10 prefix=home
shimmer apply
shimmer profile-load
shimmer profile-load 00 '*alias*'
shimmer refactor --as=iterm-utils --bin=/Applications/iTerm.app/Contents/Resources/utilities
shimmer list
shimmer cksum
shimmer remove
shimmer --version
```

Run `shimmer --help` or browse the
[Command Reference](https://pleroo-dev.github.io/shimmer/#reference) for all
options, `sources.list` syntax, manifest formats, and environment variables.

## Interactive Sandbox & Bug Reproduction

Test walkthroughs or reproduce issues against the latest `bash`, `dash`, `ksh`,
and `zsh` releases in an ephemeral container (`HOME=/sandbox`) without touching
host files:

```sh
docker build -f dockerfile.sandbox --build-arg SHELL_FAMILY=bash --build-arg SHELL_VERSION=latest -t shimmer-sandbox .
docker run --rm -it shimmer-sandbox --shell zsh --interactive 01-quickstart
docker run --rm -it -v "${PWD}/my-repro:/scenario:ro" shimmer-sandbox --shell dash
docker run --rm -v "${PWD}/my-repro:/scenario:ro" shimmer-sandbox --verify
```

A scenario directory can include any combination of `README.md`, `env`,
`sources/`, `external/`, `target/`, `config/`, `state/`, `setup.sh`, `run.sh`,
and `verify.sh`. Run `docker run --rm shimmer-sandbox --list` to see built-in
scenarios and available shells.

## Development & Documentation

Workflows are managed with [mise](https://mise.jdx.dev/) (sandbox tasks live in
`sandbox/tasks.toml`, included from `.mise.toml`):

```sh
mise run build                  # Bundle bin/shimmer from lib/
mise run ci                     # Lint, format, Bats tests, OpenSpec validation
mise run ci::docker             # Multi-shell matrix (bash, dash, ksh, yash)
mise run sandbox:01-quickstart  # Launch interactive walkthrough container
mise run sandbox:verify         # Verify all built-in sandbox scenarios
```

- [Documentation site](https://pleroo-dev.github.io/shimmer/)
- [Contributing](CONTRIBUTING.md)
- [Changelog](CHANGELOG.md)
- [Security](SECURITY.md)
