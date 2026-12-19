# Spec Delta

## MODIFIED Requirements

### Requirement: Session Manifest Compilation

`shimmer` SHALL publish `manifest.tsv` in `SHIMMER_MANIFEST_DIR` or the `shimmer` subdirectory of its resolved state directory. The payload SHALL contain a canonical target binding, the `#type\treal_path\tspec_data\tlink_path` column header, and `mtime:size:[checksum]` signatures for managed `profile.d` scripts and `bin` executables, excluding the loader. Profiles SHALL be scanned in `sort -Vf` order, using `sort -f` if unavailable; duplicate profile targets SHALL be warned about and omitted.

#### Scenario: Compiling manifest after linking
- **WHEN** `shimmer --mode=apply` or `shimmer --mode=cksum` completes
- **THEN** `manifest.tsv` in the selected directory contains canonical target paths and composite signatures

#### Scenario: Bypassing checksum for large files
- **WHEN** a target file's size exceeds `--max-cksum`
- **THEN** its signature is `mtime:size:` with the checksum omitted

#### Scenario: Excluding loader script from manifest
- **WHEN** package category scanning discovers `load-manifest.sh`
- **THEN** it is excluded from the manifest payload

#### Scenario: Manifest commented header row
- **WHEN** a new-format manifest is generated
- **THEN** the payload begins with the commented column header, following the version and checksum metadata

#### Scenario: Skipping and logging duplicate profile targets in sorted order
- **WHEN** two profile links point to the same canonical file
- **THEN** the first sorted link is recorded and stderr identifies the omitted link and target

### Requirement: Manifest Self-Integrity Verification

New manifests SHALL embed a version and payload checksum in `manifest.tsv`. The loader MUST verify the same snapshot it interprets, using the embedded checksum for the new format or `manifest.cksum` for an existing legacy pair. A malformed or unsupported new format MUST NOT fall back to the sidecar. Failed verification MUST halt startup before loading scripts in every integrity mode.

#### Scenario: Clean self-integrity check
- **WHEN** a supported snapshot matches its embedded checksum, or a legacy manifest matches its sidecar
- **THEN** the loader proceeds to downstream validation and sourcing

#### Scenario: Tamper detected on manifest
- **WHEN** the manifest payload does not match its expected checksum
- **THEN** the loader reports an error and halts before sourcing any profiles

#### Scenario: Invalid new-format manifest and leftover sidecar
- **WHEN** a new-format manifest is invalid but an old sidecar still exists
- **THEN** the loader reports failure without attempting legacy fallback

#### Scenario: Loader migrates a legacy pair
- **WHEN** an authorized loader publishes an update based on a legacy pair
- **THEN** the new snapshot is explicitly unbound and cannot establish link ownership until a CLI writer publishes a target-bound snapshot

### Requirement: Session Startup Integrity Enforcement

The loader SHALL honor `halt`, `skip`, `warn`, and `auto-update`. It MUST recompute recorded content checksums regardless of metadata matches; entries without one remain metadata-only. It SHALL source eligible existing profiles once per canonical path in natural `link_path` order (`sort -Vf`, falling back to `sort -f`). A missing profile MUST NOT be sourced or have its signature replaced with missing-file data.

#### Scenario: Halt mode on mismatch
- **WHEN** a verified signature differs or the target is missing in `halt` mode
- **THEN** startup fails with an error before sourcing the affected profile

#### Scenario: Skip mode on mismatch
- **WHEN** a profile has changed or is missing in `skip` mode
- **THEN** it is skipped, verified scripts load, and a skip notice is emitted

#### Scenario: Warn mode on mismatch
- **WHEN** an existing profile has changed in `warn` mode
- **THEN** it loads and a warning summary is emitted after loading

#### Scenario: Auto-update mode on mismatch
- **WHEN** an existing profile has changed during an authorized `auto-update` session
- **THEN** its updated signature is published, it loads, and an update notice is emitted

#### Scenario: Warning about a missing profile
- **WHEN** a profile is missing in `warn` or authorized `auto-update` mode
- **THEN** the loader reports the missing profile, continues loading eligible profiles, and retains the missing profile's previous signature

#### Scenario: Large file metadata-only verification
- **WHEN** an entry omits the checksum because its size exceeds `--max-cksum`
- **THEN** verification compares modification time and size without reading file contents

#### Scenario: Equal metadata with changed contents
- **WHEN** a file with a recorded checksum changes but retains its size and whole-second modification time
- **THEN** verification detects the content mismatch and applies the configured mode

#### Scenario: Natural version-sorted profile script execution
- **WHEN** multiple profiles are eligible for sourcing
- **THEN** the loader sources them in the selected `link_path` order

#### Scenario: Preventing duplicate profile script execution for identical real paths
- **WHEN** two eligible entries point to the same canonical path
- **THEN** the loader sources only the first sorted entry

### Requirement: Anti-Laundering Execution Gating

The loader SHALL permit automatic checksum changes only with an interactive TTY or explicit `SHIMMER_CI=1`. It SHALL require write authorization for the manifest, including the sidecar when upgrading a legacy pair, and successful publication before reporting an update. If authorization, locking, or publication fails, it SHALL warn without changing the prior snapshot.

#### Scenario: Auto-update in interactive session
- **WHEN** `auto-update` has an interactive TTY and can publish a snapshot
- **THEN** updated checksums are written atomically

#### Scenario: Auto-update in CI environment
- **WHEN** `auto-update` is selected without a TTY but `SHIMMER_CI=1` is set
- **THEN** publication is permitted subject to writer locking and write permissions

#### Scenario: Auto-update in non-interactive background session
- **WHEN** `auto-update` runs without an interactive TTY or the CI flag
- **THEN** it degrades to `warn` and does not modify the snapshot

#### Scenario: Auto-update with unwritable checksum sidecar
- **WHEN** an authorized loader reads a legacy pair whose sidecar is not writable
- **THEN** it degrades to `warn` and does not migrate or modify the pair

#### Scenario: Auto-update cannot publish
- **WHEN** authorized `auto-update` cannot lock or write the selected manifest
- **THEN** it degrades to `warn` and preserves the previous snapshot

### Requirement: Session Initialization Output Stream

The loader SHALL emit POSIX shell sourcing statements when executed directly or in eval output mode, and source directly into the calling shell otherwise. Both paths SHALL use the same eligibility and sort rules. The stream MUST preserve paths and hook arguments as literal values and pass configured hook command text unchanged to its existing evaluation step.

#### Scenario: Emitting eval stream for verified profile scripts
- **WHEN** the loader is executed directly or with `SHIMMER_OUTPUT=eval` and signatures match
- **THEN** it emits sourcing statements in natural version order on stdout and exits zero

#### Scenario: Halting eval stream on integrity failure
- **WHEN** a mismatch occurs in `halt` mode with eval output enabled
- **THEN** stderr contains the error, stdout contains a failure return, and the loader exits non-zero

#### Scenario: Skipping mismatched scripts in eval stream
- **WHEN** a mismatch occurs in `skip` mode with eval output enabled
- **THEN** the mismatched script is omitted and verified scripts are emitted in order

#### Scenario: Direct sourcing under POSIX sh and dash
- **WHEN** the loader is sourced under sh or Dash with neither Bash nor Zsh shell markers
- **THEN** it sources verified profiles directly rather than emitting commands

#### Scenario: Evaluating paths and hook arguments containing quotes
- **WHEN** eligible profile paths or hook values contain shell quoting characters
- **THEN** consuming the stream sources the same files and passes the same hook values as direct sourcing

## ADDED Requirements

### Requirement: Atomic Manifest Snapshot Publication

CLI compilation and loader auto-update SHALL publish a complete snapshot atomically under a writer lock shared by all writers for the selected manifest. A reader MUST see an entire old or new snapshot, never a partial write. An update MUST NOT overwrite a newer snapshot derived from a different input.

#### Scenario: Concurrent startup and manifest compilation
- **WHEN** startup reads while the CLI publishes a replacement
- **THEN** startup verifies and loads against one complete snapshot

#### Scenario: Interrupted or competing update
- **WHEN** publication is interrupted before commit or a competing writer publishes a newer input
- **THEN** the last valid snapshot remains readable and an outdated update cannot replace it
