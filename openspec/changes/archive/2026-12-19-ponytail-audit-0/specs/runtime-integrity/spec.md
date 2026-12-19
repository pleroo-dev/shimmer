# Spec Delta

## MODIFIED Requirements

### Requirement: Session Manifest Compilation

`shimmer` SHALL generate `manifest.tsv` in `SHIMMER_MANIFEST_DIR` or the `shimmer` subdirectory of its resolved state directory. It SHALL write the `#type\treal_path\tspec_data\tlink_path` header and record canonical realpaths and `mtime:size:[checksum]` signatures for managed `profile.d` scripts and `bin` executables, excluding the loader. It SHALL scan profile links in `sort -Vf` order, using `sort -f` if version sort is unavailable, and warn and omit duplicate profile targets.

#### Scenario: Compiling manifest after linking
- **WHEN** `shimmer --mode=apply` or `shimmer --mode=cksum` completes
- **THEN** `manifest.tsv` in the selected manifest directory contains canonical target paths and composite signatures

#### Scenario: Bypassing checksum for large files
- **WHEN** a target file's size exceeds `--max-cksum`
- **THEN** its signature is `mtime:size:` with the checksum omitted

#### Scenario: Excluding loader script from manifest
- **WHEN** package category scanning discovers `load-manifest.sh`
- **THEN** it is excluded from `manifest.tsv`

#### Scenario: Manifest commented header row
- **WHEN** `manifest.tsv` is generated
- **THEN** its first line is `#type\treal_path\tspec_data\tlink_path`

#### Scenario: Skipping and logging duplicate profile targets in sorted order
- **WHEN** two profile links point to the same canonical file
- **THEN** the first sorted link is recorded and a warning on `stderr` identifies the omitted link and target

### Requirement: Manifest Self-Integrity Verification

`shimmer` SHALL persist `manifest.cksum` alongside `manifest.tsv` in the selected manifest directory. Before validating target files or loading scripts, `load-manifest.sh` SHALL verify the checksum of `manifest.tsv` against this sidecar and MUST halt startup immediately on mismatch, regardless of `SHIMMER_INTEGRITY_MODE`.

#### Scenario: Clean self-integrity check
- **WHEN** `load-manifest.sh` is sourced and `manifest.tsv` matches `manifest.cksum`
- **THEN** it proceeds to downstream target validation and script sourcing

#### Scenario: Tamper detected on manifest
- **WHEN** `manifest.tsv` has been modified and its checksum differs from `manifest.cksum`
- **THEN** execution halts immediately with an error emitted to `stderr`, and no further profile scripts or downstream logic are executed

### Requirement: Session Startup Integrity Enforcement

The loader SHALL verify recorded signatures and honor `SHIMMER_INTEGRITY_MODE` (`halt`, `skip`, `warn`, or `auto-update`). It SHALL source eligible profile scripts in natural version order on `link_path` (`sort -Vf`, falling back to `sort -f`) and SHALL NOT source the same canonical `real_path` twice in one startup.

#### Scenario: Halt mode on mismatch
- **WHEN** `SHIMMER_INTEGRITY_MODE=halt` and a target file's signature differs
- **THEN** sourcing aborts immediately with an error without sourcing the modified file

#### Scenario: Skip mode on mismatch
- **WHEN** `SHIMMER_INTEGRITY_MODE=skip` and a profile script has changed
- **THEN** the modified script is skipped, verified scripts are loaded, and a skip notice is emitted

#### Scenario: Warn mode on mismatch
- **WHEN** `SHIMMER_INTEGRITY_MODE=warn` and an existing target file has changed
- **THEN** the script is loaded and an integrity warning summary is emitted after loading

#### Scenario: Auto-update mode on mismatch
- **WHEN** `SHIMMER_INTEGRITY_MODE=auto-update` in an authorized session and an existing profile script has changed
- **THEN** its new signature is recorded, the script is loaded, and an update notice is emitted

#### Scenario: Large file metadata-only verification
- **WHEN** an entry omits the checksum because its size exceeds `--max-cksum`
- **THEN** verification evaluates modification time and size without reading or checksumming file contents

#### Scenario: Natural version-sorted profile script execution
- **WHEN** multiple profile scripts are eligible for sourcing
- **THEN** the loader sources them sequentially in the selected `link_path` sort order

#### Scenario: Preventing duplicate profile script execution for identical real paths
- **WHEN** two verified profile entries point to the same canonical path
- **THEN** the loader sources the first sorted entry and skips the second

## ADDED Requirements

### Requirement: Portable Stat Binary Metadata Extraction

Manifest compilation and startup verification SHALL select compatible metadata flags based on the active `stat` binary, not the OS name. Only single-line numeric `mtime:size` output SHALL be accepted. A verified flag pair SHALL be reused within the process where it was detected and rechecked if it no longer yields valid metadata.

#### Scenario: Compiling under GNU stat on a Darwin or BSD host
- **WHEN** GNU `stat` is first on `PATH` during `apply` or `cksum` on Darwin or BSD
- **THEN** compilation records valid signatures that a fresh shell using BSD `stat` can verify

#### Scenario: Verifying metadata-only entries with inherited GNU stat
- **WHEN** a Darwin or BSD startup inherits GNU `stat` and reads entries above `--max-cksum`
- **THEN** the loader verifies those entries with GNU metadata flags without checksumming their contents

#### Scenario: Recovering from incompatible stat overrides
- **WHEN** pre-set stat flags yield invalid output with the active binary
- **THEN** compatible GNU or BSD flags are tried and valid metadata is accepted

#### Scenario: Invalid stat output does not corrupt a manifest row
- **WHEN** no supported `stat` format returns valid metadata during compilation
- **THEN** metadata fields stay empty rather than including malformed or multiline output

### Requirement: Explicit Manifest Directory Selection

The writer and startup loader SHALL honor `SHIMMER_MANIFEST_DIR` for both `manifest.tsv` and `manifest.cksum`. The target prefix SHALL NOT select a separate default manifest directory. An isolated custom install SHALL use a distinct manifest directory shared by its writer and loader.

#### Scenario: Using a separate manifest for a custom install
- **WHEN** the CLI writes a custom target with a distinct `SHIMMER_MANIFEST_DIR` and its startup loader uses the same setting
- **THEN** the loader reads that install's manifest and checksum sidecar, without replacing the default install's files
