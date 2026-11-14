# Spec Delta: runtime-integrity

## MODIFIED Requirements

### Requirement: Session Manifest Compilation

`shimmer` SHALL generate a standalone shell configuration manifest at
`${TARGET_DIR}/shimmer/config.rc` recording canonical realpaths and composite
signatures (`mtime:size:[checksum]`) for all `profile.d` scripts and `bin`
executables, omitting the checksum when file size exceeds `--max-hash`.

#### Scenario: Compiling manifest after linking

- **WHEN** `shimmer --mode=apply` or `shimmer --mode=snapshot` completes
- **THEN** `${TARGET_DIR}/shimmer/config.rc` is generated containing canonical
  target paths and composite signatures

#### Scenario: Bypassing checksum for large files

- **WHEN** a target file's size exceeds `--max-hash`
- **THEN** its recorded signature records `mtime:size:` with the checksum omitted

### Requirement: Session Startup Integrity Enforcement

Sourcing `config.rc` SHALL verify recorded signatures against current target
files and govern execution according to `SHIMMER_INTEGRITY_MODE`: `halt`,
`skip`, `warn`, or `auto-update`.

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
- **THEN** the new signature is recorded in `config.rc`, the script is loaded,
  and an update notice is emitted to `stderr` after loading finishes

#### Scenario: Large file metadata-only verification

- **WHEN** an entry omits the checksum because its size exceeds `--max-hash`
- **THEN** verification evaluates `mtime` and `size` without reading or
  checksumming file contents
