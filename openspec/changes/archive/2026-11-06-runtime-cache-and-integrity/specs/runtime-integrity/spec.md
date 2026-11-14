# Spec Delta: runtime-integrity

## Purpose

Compiles a deterministic, tamper-evident session manifest (config.rc) that
verifies script and binary checksums, enforces configurable integrity modes,
gates auto-updates against laundering, and provides startup debug telemetry.

## ADDED Requirements

### Requirement: Session Manifest Compilation

`shimmer` SHALL generate a standalone shell configuration manifest at
`${TARGET_DIR}/shimmer/config.rc` recording canonical realpaths and content
checksums for all `profile.d` scripts and `bin` executables.

#### Scenario: Compiling manifest after linking

- **WHEN** `shimmer --mode=apply` or `shimmer --mode=snapshot` completes
- **THEN** `${TARGET_DIR}/shimmer/config.rc` is generated containing the
  canonical target paths and checksums

### Requirement: Manifest Self-Integrity Verification

`shimmer` SHALL persist a sidecar checksum file at
`${TARGET_DIR}/shimmer/config.rc.hash`. As step zero of execution, `config.rc`
SHALL verify its own checksum against this file and MUST halt session startup
immediately if tampering or mismatch is detected, regardless of the configured
`SHIMMER_INTEGRITY_MODE`.

#### Scenario: Clean self-integrity check

- **WHEN** `config.rc` is sourced and its checksum matches `config.rc.hash`
- **THEN** it proceeds to downstream target validation and script sourcing

#### Scenario: Tamper detected on config.rc

- **WHEN** `config.rc` has been modified and its checksum differs from
  `config.rc.hash`
- **THEN** execution halts immediately with an error emitted to `stderr`, and no
  further profile scripts or downstream logic are executed

### Requirement: Session Startup Integrity Enforcement

Sourcing `config.rc` SHALL verify recorded checksums against current target
files and govern execution according to `SHIMMER_INTEGRITY_MODE`: `halt`,
`skip`, `warn`, or `auto-update`.

#### Scenario: Halt mode on mismatch

- **WHEN** `SHIMMER_INTEGRITY_MODE=halt` and a target file's checksum differs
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
- **THEN** the new checksum is recorded in `config.rc`, the script is loaded,
  and an update notice is emitted to `stderr` after loading finishes

### Requirement: Anti-Laundering Execution Gating

Automatic checksum updates in `config.rc` SHALL be gated to prevent silent
hash laundering by automated background processes.

#### Scenario: Auto-update in interactive session

- **WHEN** `SHIMMER_INTEGRITY_MODE=auto-update` and an interactive TTY is attached
- **THEN** hash updates are permitted and written to `config.rc`

#### Scenario: Auto-update in CI environment

- **WHEN** `SHIMMER_INTEGRITY_MODE=auto-update` and `SHIMMER_CI=1` is set
- **THEN** hash updates are permitted without an interactive TTY

#### Scenario: Auto-update in non-interactive background session

- **WHEN** `SHIMMER_INTEGRITY_MODE=auto-update` without an interactive TTY
  or CI flag
- **THEN** `auto-update` degrades to `warn` mode and does not modify `config.rc`

### Requirement: Startup Debug Telemetry and Step Debugging

`config.rc` SHALL support debug instrumentation via `SHIMMER_DEBUG_MODE` for
script execution timing and interactive step stepping.

#### Scenario: Time mode telemetry

- **WHEN** `SHIMMER_DEBUG_MODE=time` is set prior to sourcing `config.rc`
- **THEN** each sourced script outputs a single telemetry line containing its
  elapsed duration, abbreviated checksum, and relative package path

#### Scenario: Stutter mode step pausing

- **WHEN** `SHIMMER_DEBUG_MODE=stutter` is set prior to sourcing `config.rc`
- **THEN** each script outputs telemetry and prompts `continue stutter? [Y]`
  on `stderr`, proceeding only on `Y`, `y`, or Enter
