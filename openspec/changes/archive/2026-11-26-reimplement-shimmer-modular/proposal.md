# Proposal

## Why

The monolithic legacy implementation of `shimmer` and its test suite have been removed to align with our unified shell architecture and testing specifications. A modular reimplementation is required to cleanly separate logging, locking, CLI option parsing, symlink distribution, and manifest generation into maintainable POSIX shell modules under `lib/`, bundled into a standalone distribution executable via `mise run build`, and verified from scratch with a dual-tier Bats test suite (unit and integration).

## What Changes

- Reimplement `shimmer` using topical modules under `lib/` (`lib/log.sh`, `lib/lock.sh`, `lib/opts.sh`, `lib/link.sh`, `lib/manifest.sh`).
- Introduce a pre-generated `getoptions` CLI option parser supporting dual flag syntax (`--flag=value` / `--flag value` / `-f value`), positional mode verbs (`apply`, `snapshot`, `remove`), and mode aliasing (`rm`, `r`).
- Reimplement the runtime manifest loader at `profile.d/load-manifest.sh` verifying manifest self-integrity and target signatures across all integrity modes.
- Implement a packaging build task in `.mise.toml` (`mise run build`) that compiles option parsers and bundles `lib/*.sh` into the standalone executable `bin/shimmer`.
- Rebuild the automated test suite from scratch using Bats-core:
  - Unit tests under `test/unit/lib/*.bats` covering isolated library functions.
  - Integration tests under `test/integration/*.bats` validating the assembled CLI executable and profile loader against the specification scenarios.

## Capabilities

### New Capabilities

<!-- None -->

### Modified Capabilities

- `developer-tooling`: Adds requirement for standalone executable bundling task (`mise run build`) assembling modular library sources and pre-generated getoptions parsers into distribution targets.

## Impact

- Replaces the legacy monolithic scripts with a modular architecture and automated build pipeline.
- Replaces legacy tests in `test/*.bats` with modular unit tests and structured integration tests.
- Updates `.mise.toml` with `build` and test targets.
