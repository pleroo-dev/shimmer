# Tasks

## 1. Toolchain and Build Setup

- [x] 1.1 Pin `getoptions` and `shdoc` in `.mise.toml` and verify toolchain availability with `mise install`.
- [x] 1.2 Implement the bundling build task `mise run build` that generates `bin/shimmer` from `lib/*.sh` and pre-generated getoptions parsers, verifying executable generation.
- [x] 1.3 Refresh test sandbox helper in `test/test_helper.bash` supporting isolated sandboxes and canonical path assertions.

## 2. Core Modules and Unit Tests

- [x] 2.1 Implement `lib/log.sh` providing diagnostic log formatting and user-facing CLI error/warning helpers, verified by `bats test/unit/lib/log.bats`.
- [x] 2.2 Implement `lib/lock.sh` providing atomic process locking and stale PID reclamation, verified by `bats test/unit/lib/lock.bats`.
- [x] 2.3 Implement `lib/opts.sh` declaring option specifications, dual flag parsing, and mode verb aliasing, verified by `bats test/unit/lib/opts.bats`.
- [x] 2.4 Implement `lib/link.sh` for package traversal, collision detection, and relative symlink creation, verified by `bats test/unit/lib/link.bats`.
- [x] 2.5 Implement `lib/manifest.sh` for session manifest compilation and composite signature computation, verified by `bats test/unit/lib/manifest.bats`.

## 3. Runtime Profile Loader

- [x] 3.1 Implement `profile.d/load-manifest.sh` performing step-zero manifest self-integrity checks and enforcing integrity modes (`halt`, `skip`, `warn`, `auto-update`).
- [x] 3.2 Add anti-laundering session gating and interactive debug telemetry (`time` and `stutter` modes) in `load-manifest.sh`.

## 4. Integration Verification and Cleanup

- [x] 4.1 Implement `test/integration/01_cli_modes.bats` testing `apply`, `snapshot`, `remove` verbs, aliases, and dual flag syntax against built `bin/shimmer`.
- [x] 4.2 Implement `test/integration/02_collisions.bats` testing internal duplicate fallback and external file coexistence against built binary.
- [x] 4.3 Implement `test/integration/03_locking.bats` testing atomic concurrency locks and stale process takeover.
- [x] 4.4 Implement `test/integration/04_manifest_loader.bats` testing shell sourcing of `load-manifest.sh` across all integrity modes, anti-laundering gates, and stutter pauses.
- [x] 4.5 Remove legacy test files from `test/` and run `mise run ci` to verify zero lint, formatting, test, and OpenSpec errors.
