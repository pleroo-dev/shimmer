# Spec Delta

## MODIFIED Requirements

### Requirement: Session Manifest Compilation

`shimmer` SHALL compile `${SHIMMER_MANIFEST_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}/shimmer}/manifest.tsv` with header `#type\treal_path\tspec_data\tlink_path`, recording canonical realpaths and `mtime:size:[checksum]` signatures (omitting checksum above `--max-cksum`, excluding `load-manifest.sh`). `profile.d` links SHALL be scanned in `sort -Vf` order on `link_path`, skipping and warning on `stderr` for duplicate `real_path` targets.

#### Scenario: Compiling manifest after linking
- **WHEN** `shimmer --mode=apply` or `shimmer --mode=cksum` completes
- **THEN** `${STATE_DIR}/shimmer/manifest.tsv` is generated containing canonical target paths and composite signatures

#### Scenario: Bypassing checksum for large files
- **WHEN** a target file's size exceeds `--max-cksum`
- **THEN** its recorded signature records `mtime:size:` with the checksum omitted

#### Scenario: Excluding loader script from manifest
- **WHEN** package category scanning discovers `load-manifest.sh`
- **THEN** it is excluded from `manifest.tsv` so the loader does not source itself

#### Scenario: Manifest commented header row
- **WHEN** `manifest.tsv` is generated
- **THEN** its first line is `#type\treal_path\tspec_data\tlink_path`

#### Scenario: Skipping and logging duplicate profile.d targets in version-sort order
- **WHEN** `profile.d/10--work--git--aliases.sh` and `profile.d/50--other--git--aliases.sh` (or legacy `profile.d/git--aliases.sh`) both resolve to the same canonical script path during `apply` or `cksum`
- **THEN** `profile.d/10--work--git--aliases.sh` is recorded in `manifest.tsv`, the later sorted symlink is omitted from `manifest.tsv`, and a warning identifying the skipped duplicate symlink and target is written to `stderr`

### Requirement: Session Startup Integrity Enforcement

Sourcing `load-manifest.sh` SHALL verify recorded signatures in `manifest.tsv` against current target files, govern execution according to `SHIMMER_INTEGRITY_MODE` (`halt`, `skip`, `warn`, or `auto-update`), and evaluate verified `profile.d` scripts ordered by natural version sort (`sort -Vf`) on their recorded `link_path`, skipping any subsequent `profile.d` entry whose canonical `real_path` has already been sourced in the current pass.

#### Scenario: Halt mode on mismatch
- **WHEN** `SHIMMER_INTEGRITY_MODE=halt` and a target file's signature differs
- **THEN** sourcing aborts immediately, emitting an error to `stderr` without sourcing the modified file

#### Scenario: Skip mode on mismatch
- **WHEN** `SHIMMER_INTEGRITY_MODE=skip` and a `profile.d` script has changed
- **THEN** the modified script is skipped while verified scripts are loaded, and a skip notice is emitted to `stderr` after loading finishes

#### Scenario: Warn mode on mismatch
- **WHEN** `SHIMMER_INTEGRITY_MODE=warn` and a target file has changed
- **THEN** the script is loaded and an integrity warning summary is emitted to `stderr` after loading finishes

#### Scenario: Auto-update mode on mismatch
- **WHEN** `SHIMMER_INTEGRITY_MODE=auto-update` in an authorized session
- **THEN** the new signature is recorded in `manifest.tsv`, the script is loaded, and an update notice is emitted to `stderr` after loading finishes

#### Scenario: Large file metadata-only verification
- **WHEN** an entry omits the checksum because its size exceeds `--max-cksum`
- **THEN** verification evaluates `mtime` and `size` without reading or checksumming file contents

#### Scenario: Natural version-sorted profile script execution
- **WHEN** multiple `profile.d` scripts are verified for sourcing
- **THEN** scripts are executed sequentially in order of `sort -Vf` on their recorded `link_path`

#### Scenario: Preventing duplicate profile script execution for identical real paths
- **WHEN** `manifest.tsv` contains two verified `P` entries with different `link_path` values pointing to the same `real_path`
- **THEN** `load-manifest.sh` sources the first entry in `sort -Vf` order and skips sourcing the second entry
