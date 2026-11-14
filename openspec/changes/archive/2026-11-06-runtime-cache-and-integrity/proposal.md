# Proposal: Runtime Cache, Integrity Checks, and Debug Telemetry

## Why

Sourcing shell profile scripts on session startup via dynamic directory loops
incurs filesystem traversal latency and risks executing silently modified or
malicious scripts. A compiled, tamper-evident startup manifest (`config.rc`)
recording canonical target realpaths and content checksums provides fast,
deterministic session startup, transparent tamper detection, interactive debug
telemetry, and automated anti-laundering security gates.

## What Changes

- Add `--mode=snapshot` to `shimmer` and automatically compile the session
  manifest at `${TARGET_DIR}/shimmer/config.rc` upon `apply` or `snapshot`.
- Persist a sidecar checksum file at `${TARGET_DIR}/shimmer/config.rc.hash` and
  enforce a mandatory step-zero self-integrity check that halts execution if
  `config.rc` itself has been modified.
- Add `--help` and `-h` flags to display comprehensive usage, options, integrity
  modes, and debug profiling documentation with zero exit status.
- Record canonical physical targets and checksums for all `profile.d/*` scripts
  (to be sourced) and `bin/*` executables (tracked for integrity without
  execution).
- Implement 4 integrity modes in `config.rc` governed by
  `SHIMMER_INTEGRITY_MODE=[halt|skip|warn|auto-update]` (default `warn`):
  - `halt`: Abort sourcing immediately if any checksum mismatch is detected.
  - `skip`: Skip loading mismatched profile scripts while sourcing verified
    scripts, reporting skipped items after loading.
  - `warn`: Source scripts anyway and emit an integrity warning summary after
    loading completes.
  - `auto-update`: Recompute and update the hash in `config.rc`, source the
    script, and emit an update notice after loading completes.
- Implement anti-laundering execution gates for `auto-update`: only permit
  updating when an interactive TTY is attached (`-t 0 && -t 1`) or in explicit
  CI mode (`SHIMMER_CI=1`). In non-interactive contexts (cron, background
  subshells, IDEs), `auto-update` safely degrades to `warn`.
- Implement startup debug profiling governed by
  `SHIMMER_DEBUG_MODE=[time|stutter]`:
  - `time`: Probe high-resolution timing (`date --help` check for GNU date
    `%s%N`, falling back to standard `%s`) and print single-line telemetry
    (`[<time>] [<hash>] <subdir/path>`).
  - `stutter`: Display telemetry and prompt to pause between each script using
    `printf 'continue stutter? [Y] ' >&2` and `read -r </dev/tty`, cancelling
    the loading sequence if any response other than `Y`, `y`, or Enter is
    entered.
- Document Homebrew coreutils availability for macOS users desiring
  high-resolution timing.

## Capabilities

### New Capabilities

- `runtime-integrity`: Compilation of the session manifest, checksum
  verification of `profile.d` and `bin` targets, integrity mode enforcement
  (`halt`, `skip`, `warn`, `auto-update`), anti-laundering gates, and startup
  debug telemetry (`time`, `stutter`).

### Modified Capabilities

- `symlink-distribution`: Extends operation modes to include `--mode=snapshot`
  and compiles the runtime manifest upon completion of `apply`.

## Impact

- Adds manifest compilation to `shimmer/bin/shimmer`.
- Adds test suites covering manifest generation, integrity modes, anti-tamper
  gates, and debug profiling.
- Updates documentation in `README.md`.
