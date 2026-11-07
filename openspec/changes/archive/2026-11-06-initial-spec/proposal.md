# Proposal: Initial Spec for Shimmer

## Why

Modular software packages and dotfiles organize executables, profile hooks,
and libraries into distinct package subtrees. To deploy these components into
standard execution environments (such as `${HOME}/.local`), a lightweight,
POSIX-compliant shim and symlink management tool named `shimmer` is required.
This tool discovers modular packages, applies predictable namespacing, resolves
naming collisions with namespaced fallbacks, supports non-destructive coexistence
with external files, provides process locking, and establishes an automated
developer workflow powered by `mise`.

## What Changes

- Deliver a POSIX-compliant `./shimmer/bin/shimmer` shell script that avoids
  non-standard shell extensions and uses `test` instead of bracketed syntax
  (`[` / `[[`).
- Implement strict POSIX option grammar where options (`--mode`, `--source-dir`,
  `--target-dir`, `--state-dir`) precede positional category arguments.
- Implement operation modes (`--mode=apply` for linking and `--mode=remove` for
  pruning owned symlinks).
- Implement process locking via `${state_dir}/shimmer-<HASH>.lock` using POSIX
  `cksum` on `SOURCE_DIR`, with PID tracking and automatic signal traps.
- Implement package discovery inspecting immediate subdirectories under
  `SOURCE_DIR`, ignoring hidden (`.*`) and underscore-prefixed (`_*`)
  directories.
- Implement category traversal using a combined configuration pattern: CLI
  positional parameters take precedence, followed by `SHIMMER_CATEGORIES` (or
  `SHIMMER_SUBDIRS`), defaulting to `bin profile.d`.
- Implement category-specific link naming:
  - `profile.d`: Always prefix link names with `${pkg}--${basename}`.
  - `bin`: Link as `${basename}` when unique; when duplicate basenames occur
    across packages, fall back to `${pkg}--${basename}` and emit a post-loop
    warning on `stderr`.
- Target destination defaults to
  `${SHIMMER_TARGET:-${LOCAL_PREFIX:-${TARGET_DIR:-${HOME}/.local}}}`, ensuring
  target directories exist before creating relative symlinks (`ln -s -r`).
- Preserve pre-existing external files and non-shimmer symlinks at destination
  paths without overwriting, falling back to `${pkg}--${basename}` with an
  informative warning on `stderr`.
- Structure `shimmer` as a self-hosted package at `shimmer/bin/shimmer` with
  automatic `bin/../..` repository root resolution when invoked from a `bin`
  directory.
- Establish a reproducible developer workflow using `mise` containing
  `bats-core`, `shellcheck`, `shfmt`, and `markdownlint-cli2` (verifying
  `README.md` and `openspec/` documentation).

## Capabilities

### New Capabilities

- `symlink-distribution`: Discovery of modular packages, calculation of
  destination link names with collision fallback, creation and pruning of
  relative symlinks, option parsing, process locking, and conflict reporting.
- `developer-tooling`: Tooling configuration via `mise` providing `bats-core`,
  `shellcheck`, `shfmt`, and `markdownlint-cli2` for local development and CI.

### Modified Capabilities

No existing capabilities are modified; this is the initial specification.

## Impact

- Delivers `shimmer/bin/shimmer` as a pure POSIX `sh` script.
- Adds `.mise.toml` for local environment management.
- Adds test suites under `test/` utilizing Bats.
- Requires standard POSIX shell runtime and GNU `ln` supporting relative link
  creation (`-r`).
