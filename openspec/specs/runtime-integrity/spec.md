# Runtime Integrity Specification

## Purpose

Compiles a deterministic, tamper-evident session manifest (`manifest.tsv`) and
loader script (`load-manifest.sh`) that verifies script and binary checksums,
enforces configurable integrity modes, gates auto-updates against laundering,
and provides startup debug telemetry.

## Requirements

### Requirement: Session Manifest Compilation

`shimmer` SHALL publish `manifest.tsv` in the selected manifest directory. Its payload SHALL record the canonical install target and canonical paths with `mtime:size:[checksum]` signatures for managed `bin` executables and `profile.d` scripts, excluding the loader. Profiles SHALL be scanned in `sort -Vf` order (`sort -f` if unavailable); duplicate profile targets SHALL be reported and omitted.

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
- **THEN** the first line is `#shimmer-manifest-v1<TAB><checksum>`
- **AND** the checksummed payload starts with the `#type\treal_path\tspec_data\tlink_path` column header, followed by the `#target<TAB><canonical target>` line and the manifest rows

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

#### Scenario: Large file metadata-only verification
- **WHEN** an entry omits the checksum because its size exceeds `--max-cksum`
- **THEN** verification compares modification time and size without reading file contents

#### Scenario: Natural version-sorted profile script execution
- **WHEN** multiple profiles are eligible for sourcing
- **THEN** the loader sources them in the selected `link_path` order

#### Scenario: Preventing duplicate profile script execution for identical real paths
- **WHEN** two eligible entries point to the same canonical path
- **THEN** the loader sources only the first sorted entry

#### Scenario: Warning about a missing profile
- **WHEN** a profile is missing in `warn` or authorized `auto-update` mode
- **THEN** the loader reports the missing profile, continues loading eligible profiles, and retains the missing profile's previous signature

#### Scenario: Equal metadata with changed contents
- **WHEN** a file with a recorded checksum changes but retains its size and whole-second modification time
- **THEN** verification detects the content mismatch and applies the configured mode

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

### Requirement: Startup Debug Telemetry and Step Debugging

`load-manifest.sh` SHALL support debug instrumentation via `SHIMMER_DEBUG_MODE`
for script execution timing (`timed`) and interactive step stepping (`paused`).
Unrecognized `SHIMMER_DEBUG_MODE` values SHALL be ignored without emitting
telemetry or pausing.

#### Scenario: Timed mode telemetry
- **WHEN** `SHIMMER_DEBUG_MODE=timed` is set prior to sourcing `load-manifest.sh`
- **THEN** each sourced script outputs a single telemetry line containing its elapsed duration, abbreviated checksum, and relative package path, followed by an overall summary line

#### Scenario: Paused mode step pausing
- **WHEN** `SHIMMER_DEBUG_MODE=paused` is set prior to sourcing `load-manifest.sh`
- **THEN** each script outputs telemetry and prompts `continue paused? [Y]` on `stderr`, proceeding only on `Y`, `y`, or Enter

#### Scenario: Ignoring unrecognized debug mode values
- **WHEN** `SHIMMER_DEBUG_MODE` is set to an unsupported value such as `time`, `stutter`, or `verbose`
- **THEN** `load-manifest.sh` loads verified profile scripts normally without emitting timing telemetry or prompting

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

### Requirement: Modular Function Architecture and Session Teardown

The `load-manifest.sh` script SHALL be structured as modular single-purpose
functions called by an internal driver. All internal functions, loop indices,
and scratch variables SHALL be strictly namespaced with the `_shimmer_` prefix.
Sourcing the loader MUST NOT leak internal state or unset unrelated generic
variables in the calling shell environment, explicitly cleaning up only
`_shimmer_*` functions and variables via `unset -f` and `unset` upon completion.

#### Scenario: Script function encapsulation and teardown
- **WHEN** `load-manifest.sh` is sourced in an interactive or subshell session
- **THEN** internal `_shimmer_*` functions and temporary variables are unset upon completion, leaving no leaked state in the calling environment

#### Scenario: Session teardown on paused mode cancellation
- **WHEN** `SHIMMER_DEBUG_MODE=paused` is active and the user declines the continuation prompt
- **THEN** loading halts cleanly and all internal `_shimmer_*` functions and variables are unset without leaking state into the calling shell

#### Scenario: Preserving user environment variables on session teardown
- **WHEN** a shell session defines generic variables such as `_target`, `_arg`, or `_type` prior to sourcing `load-manifest.sh`
- **THEN** those user variables remain intact and defined after `load-manifest.sh` finishes execution

#### Scenario: Optimized stat flag detection
- **WHEN** `load-manifest.sh` is sourced repeatedly in interactive shell startups
- **THEN** it resolves stat format flags without executing redundant `stat` probe commands on every invocation

### Requirement: Session Startup Profile Hooks

`load-manifest.sh` SHALL evaluate `SHIMMER_PROFILE_POST_COMMAND` and `SHIMMER_PROFILE_PRE_COMMAND` inside isolated subshells for each iterated `profile.d` item. The execution environment MUST expose runtime context variables without modifying active shell state, and emit equivalent subshell wrappers in eval stream mode.

#### Scenario: Sourced mode post-hook subshell execution
- **WHEN** `SHIMMER_PROFILE_POST_COMMAND` is set and `load-manifest.sh` is sourced
- **THEN** the command is evaluated within an isolated subshell for each sourced `profile.d` script

#### Scenario: Context variable availability in hook subshell
- **WHEN** `SHIMMER_PROFILE_POST_COMMAND` is evaluated
- **THEN** `SHIMMER_HOOK_SCRIPT` contains the link name, `SHIMMER_HOOK_TARGET` contains the script path, `SHIMMER_HOOK_STATUS` contains the script exit code, and `SHIMMER_PRE_PATH` contains the prior `$PATH`

#### Scenario: Semicolon-separated hook command sequence
- **WHEN** `SHIMMER_PROFILE_POST_COMMAND` contains multiple commands or functions separated by semicolons
- **THEN** each command is executed sequentially within the hook subshell

#### Scenario: Active shell state isolation
- **WHEN** `SHIMMER_PROFILE_POST_COMMAND` defines variables, aliases, or functions in its subshell
- **THEN** the active shell calling `load-manifest.sh` retains no scratch variables or functions from the hook

#### Scenario: Eval stream mode hook emission
- **WHEN** `load-manifest.sh` is invoked with `SHIMMER_OUTPUT=eval` or `--eval` and `SHIMMER_PROFILE_POST_COMMAND` is set
- **THEN** the emitted output stream contains subshell evaluation blocks wrapping `SHIMMER_PROFILE_POST_COMMAND` with all hook context variables

### Requirement: Path Delta Observability Utility

The project SHALL provide `lib/debug/path-delta.sh` to analyze changes between `SHIMMER_PRE_PATH` and the current `$PATH` upon profile script execution, outputting compact `~PATH` summaries reporting added entries (`+<dir>`), removed entries (`-<dir>`), and reorderings formatted with post-state pairs (`<first> <-> <second>`).

#### Scenario: Reporting additions and removals
- **WHEN** a profile script adds or removes directories in `$PATH`
- **THEN** `lib/debug/path-delta.sh` emits `~PATH` reporting added (`+`) and removed (`-`) directories

#### Scenario: Reporting directory reordering with post-state pairs
- **WHEN** a profile script reorders existing directories in `$PATH` without adding or removing entries
- **THEN** `lib/debug/path-delta.sh` emits `~PATH` showing the post-state reordered elements (`<first> <-> <second>`)

#### Scenario: Silent pass on unchanged PATH
- **WHEN** a profile script does not modify `$PATH`
- **THEN** `lib/debug/path-delta.sh` produces no output and exits 0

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

The writer and startup loader SHALL honor `SHIMMER_MANIFEST_DIR` for `manifest.tsv`, defaulting to the `shimmer` subdirectory of their resolved state directory. The loader SHALL consult `manifest.cksum` in the selected directory only for legacy reads. The target prefix SHALL NOT select a separate default manifest directory. An isolated custom install SHALL use a distinct manifest directory shared by its writer and loader.

#### Scenario: Using a separate manifest for a custom install
- **WHEN** the CLI writes a custom target with a distinct `SHIMMER_MANIFEST_DIR` and its startup loader uses the same setting
- **THEN** the loader reads that install's snapshot without replacing the default install's files

#### Scenario: Reading a legacy pair in a separate manifest directory
- **WHEN** the selected manifest directory holds a legacy TSV and checksum pair
- **THEN** the loader reads both files from that directory

### Requirement: Atomic Manifest Snapshot Publication

CLI compilation and loader auto-update SHALL publish a complete snapshot atomically under a writer lock shared by all writers for the selected manifest. A reader MUST see an entire old or new snapshot, never a partial write. An update MUST NOT overwrite a newer snapshot derived from a different input.

#### Scenario: Concurrent startup and manifest compilation
- **WHEN** startup reads while the CLI publishes a replacement
- **THEN** startup verifies and loads against one complete snapshot

#### Scenario: Interrupted or competing update
- **WHEN** publication is interrupted before commit or a competing writer publishes a newer input
- **THEN** the last valid snapshot remains readable and an outdated update cannot replace it
