# Runtime Integrity Specification

## Purpose

Compiles a deterministic, tamper-evident session manifest (`manifest.tsv`) and
loader script (`load-manifest.sh`) that verifies script and binary checksums,
enforces configurable integrity modes, gates auto-updates against laundering,
and provides startup debug telemetry.

## Requirements

### Requirement: Session Manifest Compilation

`shimmer` SHALL generate a session manifest data file at
`${SHIMMER_MANIFEST_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}/shimmer}/manifest.tsv`
recording canonical realpaths and composite signatures (`mtime:size:[checksum]`)
for all `profile.d` scripts and `bin` executables, omitting checksums when file
size exceeds `--max-hash`, and excluding `load-manifest.sh` from the recorded
entries.

#### Scenario: Compiling manifest after linking

- **WHEN** `shimmer --mode=apply` or `shimmer --mode=snapshot` completes
- **THEN** `${STATE_DIR}/shimmer/manifest.tsv` is generated containing
  canonical target paths and composite signatures

#### Scenario: Bypassing checksum for large files

- **WHEN** a target file's size exceeds `--max-hash`
- **THEN** its recorded signature records `mtime:size:` with the checksum omitted

#### Scenario: Excluding loader script from manifest

- **WHEN** package category scanning discovers `load-manifest.sh`
- **THEN** it is excluded from `manifest.tsv` so the loader does not source itself

### Requirement: Manifest Self-Integrity Verification

`shimmer` SHALL persist a sidecar checksum file at
`${SHIMMER_MANIFEST_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}/shimmer}/manifest.hash`.
As step zero of execution, `load-manifest.sh` SHALL verify the checksum of
`manifest.tsv` against this file and MUST halt session startup immediately if
tampering or mismatch is detected, regardless of the configured
`SHIMMER_INTEGRITY_MODE`.

#### Scenario: Clean self-integrity check

- **WHEN** `load-manifest.sh` is sourced and `manifest.tsv` matches `manifest.hash`
- **THEN** it proceeds to downstream target validation and script sourcing

#### Scenario: Tamper detected on manifest

- **WHEN** `manifest.tsv` has been modified and its checksum differs from
  `manifest.hash`
- **THEN** execution halts immediately with an error emitted to `stderr`, and no
  further profile scripts or downstream logic are executed

### Requirement: Session Startup Integrity Enforcement

Sourcing `load-manifest.sh` SHALL verify recorded signatures in `manifest.tsv`
against current target files and govern execution according to
`SHIMMER_INTEGRITY_MODE`: `halt`, `skip`, `warn`, or `auto-update`.

#### Scenario: Halt mode on mismatch

- **WHEN** `SHIMMER_INTEGRITY_MODE=halt` and a target file's signature differs
- **THEN** sourcing aborts immediately, emitting an error to `stderr` without
  sourcing the modified file

#### Scenario: Skip mode on mismatch

- **WHEN** `SHIMMER_INTEGRITY_MODE=skip` and a `profile.d` script has changed
- **THEN** the modified script is skipped while verified scripts are loaded,
  and a skip notice is emitted to `stderr` after loading finishes

#### Scenario: Warn mode on mismatch

- **WHEN** `SHIMMER_INTEGRITY_MODE=warn` and a target file has changed
- **THEN** the script is loaded and an integrity warning summary is emitted to
  `stderr` after loading finishes

#### Scenario: Auto-update mode on mismatch

- **WHEN** `SHIMMER_INTEGRITY_MODE=auto-update` in an authorized session
- **THEN** the new signature is recorded in `manifest.tsv`, the script is loaded,
  and an update notice is emitted to `stderr` after loading finishes

#### Scenario: Large file metadata-only verification

- **WHEN** an entry omits the checksum because its size exceeds `--max-hash`
- **THEN** verification evaluates `mtime` and `size` without reading or
  checksumming file contents

### Requirement: Anti-Laundering Execution Gating

Automatic checksum updates in `manifest.tsv` SHALL be gated to prevent silent
hash laundering by automated background processes.

#### Scenario: Auto-update in interactive session

- **WHEN** `SHIMMER_INTEGRITY_MODE=auto-update` and an interactive TTY is attached
- **THEN** hash updates are permitted and written to `manifest.tsv`

#### Scenario: Auto-update in CI environment

- **WHEN** `SHIMMER_INTEGRITY_MODE=auto-update` and `SHIMMER_CI=1` is set
- **THEN** hash updates are permitted without an interactive TTY

#### Scenario: Auto-update in non-interactive background session

- **WHEN** `SHIMMER_INTEGRITY_MODE=auto-update` without an interactive TTY
  or CI flag
- **THEN** `auto-update` degrades to `warn` mode and does not modify `manifest.tsv`

### Requirement: Startup Debug Telemetry and Step Debugging

`load-manifest.sh` SHALL support debug instrumentation via `SHIMMER_DEBUG_MODE`
for script execution timing and interactive step stepping.

#### Scenario: Time mode telemetry

- **WHEN** `SHIMMER_DEBUG_MODE=time` is set prior to sourcing `load-manifest.sh`
- **THEN** each sourced script outputs a single telemetry line containing its
  elapsed duration, abbreviated checksum, and relative package path

#### Scenario: Stutter mode step pausing

- **WHEN** `SHIMMER_DEBUG_MODE=stutter` is set prior to sourcing `load-manifest.sh`
- **THEN** each script outputs telemetry and prompts `continue stutter? [Y]`
  on `stderr`, proceeding only on `Y`, `y`, or Enter
