# Spec Delta

## ADDED Requirements

### Requirement: Manifest Snapshot Compilation

`shimmer` SHALL publish `manifest.tsv` in the selected manifest directory recording the canonical install target and canonical paths with `mtime:size:[checksum]` signatures for managed `bin` executables and `profile.d` scripts. Profiles SHALL be scanned in `sort -Vf` order (`sort -f` if unavailable); duplicate profile targets SHALL be reported and omitted.

#### Scenario: Compiling manifest after linking
- **WHEN** `shimmer --mode=apply` or `shimmer --mode=cksum` completes
- **THEN** `manifest.tsv` in the selected directory contains canonical target paths and composite signatures

#### Scenario: Bypassing checksum for large files
- **WHEN** a target file's size exceeds `--max-cksum`
- **THEN** its signature is `mtime:size:` with the checksum omitted

#### Scenario: Manifest commented header row
- **WHEN** a new-format manifest is generated
- **THEN** the first line is `#shimmer-manifest-v1<TAB><checksum>`
- **AND** the checksummed payload starts with the `#type\treal_path\tspec_data\tlink_path` column header, followed by the `#target<TAB><canonical target>` line and the manifest rows

#### Scenario: Skipping and logging duplicate profile targets in sorted order
- **WHEN** two profile links point to the same canonical file
- **THEN** the first sorted link is recorded and stderr identifies the omitted link and target

### Requirement: Embedded Manifest Self-Integrity Verification

Manifests SHALL use the `#shimmer-manifest-v1` header embedding a payload checksum. `shimmer profile-load` MUST verify the snapshot it interprets before evaluating entries and SHALL NOT accept legacy `manifest.cksum` or `manifest.hash` sidecars. Verification failure MUST halt before emitting sourcing statements; a missing `manifest.tsv` SHALL succeed silently.

#### Scenario: Clean self-integrity check
- **WHEN** a `#shimmer-manifest-v1` snapshot matches its embedded checksum
- **THEN** `shimmer profile-load` proceeds to entry verification and stream emission

#### Scenario: Tamper detected on manifest
- **WHEN** the manifest payload does not match its embedded checksum
- **THEN** `shimmer profile-load` reports an error to stderr, emits a failure return statement on stdout, and exits non-zero without emitting any profile sourcing statements

#### Scenario: Rejecting legacy sidecar manifests
- **WHEN** the selected manifest directory contains a legacy manifest without the `#shimmer-manifest-v1` header, even when `manifest.cksum` or `manifest.hash` exists
- **THEN** `shimmer profile-load` rejects the manifest with an integrity tamper error and directs the user to regenerate it with `shimmer cksum`

#### Scenario: Missing manifest on fresh install
- **WHEN** `manifest.tsv` does not exist in the selected manifest directory
- **THEN** `shimmer profile-load` emits nothing on stdout or stderr and exits 0

### Requirement: Filtered Profile Loading

`shimmer profile-load` SHALL accept zero or more positional filters matched against each profile link basename (stripping `profile.d/`). Plain filters match as prefixes, filters with glob metacharacters (`*`, `?`, `[`) match as POSIX globs, and multiple filters combine with OR in natural `link_path` order with per-entry checks scoped to matched `P` entries.

#### Scenario: Prefix matching without glob metacharacters
- **WHEN** `shimmer profile-load 00` runs with profiles `00--home--foo--env.sh` and `50--home--pkg--port8000.sh`
- **THEN** only `00--home--foo--env.sh` is verified and emitted

#### Scenario: Glob pattern matching
- **WHEN** `shimmer profile-load '*alias*'` runs with profiles `00--home--foo--aliases.sh` and `50--home--foo--env.sh`
- **THEN** only `00--home--foo--aliases.sh` is verified and emitted

#### Scenario: Combining multiple filters with logical OR
- **WHEN** `shimmer profile-load 00 '*alias*'` runs
- **THEN** profiles matching either filter are emitted once each in natural `link_path` order

#### Scenario: Scoping verification to matched entries
- **WHEN** `shimmer profile-load 00` runs in `halt` mode while an unmatched `50--home--pkg--broken.sh` script or `bin/` file has a mismatch
- **THEN** manifest self-integrity is still verified, and the command succeeds emitting only matched `00` profiles

### Requirement: Profile-Load Output Stream

`shimmer profile-load` SHALL emit POSIX sourcing statements on stdout suitable for `. <(/path/to/shimmer profile-load)` and `eval "$(/path/to/shimmer profile-load)"`. Normal output without hooks or debug mode SHALL emit only literal single-quoted sourcing lines without creating caller variables or functions, preserving hook command text verbatim.

#### Scenario: Emitting POSIX sourcing statements for verified profile scripts
- **WHEN** `shimmer profile-load` runs with matching signatures and no hooks or debug mode
- **THEN** stdout contains only single-quoted `. '<target>'` statements in natural version order and exits zero

#### Scenario: Halting stream on integrity failure
- **WHEN** a mismatch or tamper occurs in `halt` mode
- **THEN** stderr contains the error, stdout contains `return 1 2>/dev/null || exit 1`, and `shimmer profile-load` exits non-zero

#### Scenario: Skipping mismatched scripts in stream
- **WHEN** a mismatch occurs in `skip` mode
- **THEN** the mismatched script is omitted, verified scripts are emitted in order, and a skip notice is written to stderr

#### Scenario: Evaluating paths and hook arguments containing quotes
- **WHEN** eligible profile paths or hook values contain shell quoting characters
- **THEN** consuming the emitted stream sources the same files and passes the same literal hook values

#### Scenario: Preserving caller shell environment in normal mode
- **WHEN** a shell consumes `shimmer profile-load` output with no hooks and no debug mode
- **THEN** no internal `_shimmer_*` variables or functions are created or left in the calling shell and existing caller variables remain intact

### Requirement: Profile-Load Startup Hooks

`shimmer profile-load` SHALL emit isolated subshell wrappers for `SHIMMER_PROFILE_PRE_COMMAND` and `SHIMMER_PROFILE_POST_COMMAND` around each iterated `profile.d` item, exposing runtime context variables without modifying active shell state and unsetting hook scratch variables after use.

#### Scenario: Pre-hook and post-hook subshell emission
- **WHEN** `SHIMMER_PROFILE_PRE_COMMAND` or `SHIMMER_PROFILE_POST_COMMAND` is set and `shimmer profile-load` runs
- **THEN** stdout wraps each sourced profile script with isolated subshell evaluation blocks for the configured hooks

#### Scenario: Context variable availability in hook subshell
- **WHEN** `SHIMMER_PROFILE_POST_COMMAND` is evaluated in the emitted stream
- **THEN** `SHIMMER_HOOK_SCRIPT` contains the link name, `SHIMMER_HOOK_TARGET` contains the script path, `SHIMMER_HOOK_STATUS` contains the script exit code, and `SHIMMER_PRE_PATH` contains the prior `$PATH`

#### Scenario: Semicolon-separated hook command sequence
- **WHEN** `SHIMMER_PROFILE_POST_COMMAND` contains multiple commands or functions separated by semicolons
- **THEN** each command is executed sequentially within the hook subshell

#### Scenario: Active shell state isolation
- **WHEN** `SHIMMER_PROFILE_POST_COMMAND` defines variables, aliases, or functions in its subshell
- **THEN** the calling shell consuming the stream retains no scratch variables or functions from the hook

### Requirement: Manifest Directory Resolution

The CLI writer and `shimmer profile-load` SHALL honor `SHIMMER_MANIFEST_DIR` (and `--state-dir` when `SHIMMER_MANIFEST_DIR` is unset) for `manifest.tsv`, defaulting to the `shimmer` subdirectory of the resolved state directory. Target prefixes SHALL NOT select a separate default manifest directory.

#### Scenario: Using a separate manifest for a custom install
- **WHEN** the CLI writes a custom target with a distinct `SHIMMER_MANIFEST_DIR` and `shimmer profile-load` uses the same setting
- **THEN** `shimmer profile-load` reads that install's snapshot without affecting the default install's files

#### Scenario: Overriding state directory via CLI flag
- **WHEN** `shimmer profile-load --state-dir=/tmp/state` (or `shimmer --state-dir=/tmp/state --mode=profile-load`) runs without `SHIMMER_MANIFEST_DIR`
- **THEN** `shimmer profile-load` reads `/tmp/state/shimmer/manifest.tsv`

## MODIFIED Requirements

### Requirement: Session Startup Integrity Enforcement

`shimmer profile-load` SHALL run read-only and honor `halt`, `skip`, and `warn` (default), degrading retired `auto-update` to `warn` with a stderr notice. It MUST recompute recorded content checksums regardless of metadata matches and emit eligible existing profiles once per canonical path in natural `link_path` order (`sort -Vf`, fallback `sort -f`), omitting missing files.

#### Scenario: Halt mode on mismatch
- **WHEN** a verified signature differs or the target is missing in `halt` mode
- **THEN** `shimmer profile-load` writes an error to stderr, emits a failure return statement on stdout, and exits non-zero before emitting the affected profile

#### Scenario: Skip mode on mismatch
- **WHEN** a profile has changed or is missing in `skip` mode
- **THEN** it is skipped, verified scripts are emitted, and a skip notice is written to stderr

#### Scenario: Warn mode on mismatch
- **WHEN** an existing profile has changed in `warn` mode
- **THEN** it is emitted and a warning summary is written to stderr

#### Scenario: Auto-update mode on mismatch
- **WHEN** `SHIMMER_INTEGRITY_MODE=auto-update` encounters a mismatch
- **THEN** `shimmer profile-load` emits a deprecation warning to stderr directing the user to `shimmer cksum`, degrades to `warn`, and does not modify `manifest.tsv`

#### Scenario: Large file metadata-only verification
- **WHEN** an entry omits the checksum because its size exceeds `--max-cksum`
- **THEN** verification compares modification time and size without reading file contents

#### Scenario: Natural version-sorted profile script execution
- **WHEN** multiple profiles are eligible for sourcing
- **THEN** `shimmer profile-load` emits them in the selected `link_path` order

#### Scenario: Preventing duplicate profile script execution for identical real paths
- **WHEN** two eligible entries point to the same canonical path
- **THEN** `shimmer profile-load` emits only the first sorted entry

#### Scenario: Warning about a missing profile
- **WHEN** a profile is missing in `warn` mode
- **THEN** `shimmer profile-load` reports the missing profile to stderr and continues emitting eligible profiles

#### Scenario: Equal metadata with changed contents
- **WHEN** a file with a recorded checksum changes but retains its size and whole-second modification time
- **THEN** verification detects the content mismatch and applies the configured mode

### Requirement: Startup Debug Telemetry and Step Debugging

`shimmer profile-load` SHALL support debug instrumentation via `SHIMMER_DEBUG_MODE` for script execution timing (`timed`) and interactive step stepping (`paused`) by emitting flat POSIX shell wrappers around each sourced profile, a summary line, and targeted teardown of emitted scratch state. Unrecognized `SHIMMER_DEBUG_MODE` values SHALL be ignored without emitting telemetry or pausing.

#### Scenario: Timed mode telemetry
- **WHEN** `SHIMMER_DEBUG_MODE=timed` is set when invoking `shimmer profile-load`
- **THEN** consuming the emitted stream prints a single telemetry line containing elapsed duration, abbreviated checksum, and relative package path for each sourced script, followed by a summary line reporting checksum, load, and total durations

#### Scenario: Paused mode step pausing
- **WHEN** `SHIMMER_DEBUG_MODE=paused` is set when invoking `shimmer profile-load`
- **THEN** consuming the emitted stream prints telemetry and prompts `continue paused? [Y]` on stderr before each script, reading from `/dev/tty` when available or standard input otherwise, proceeding only on `Y`, `y`, or Enter and cleaning up emitted scratch state on cancel

#### Scenario: Ignoring unrecognized debug mode values
- **WHEN** `SHIMMER_DEBUG_MODE` is set to an unsupported value such as `time`, `stutter`, or `verbose`
- **THEN** `shimmer profile-load` emits verified profile sourcing statements normally without timing telemetry or prompting

### Requirement: Atomic Manifest Snapshot Publication

CLI compilation SHALL publish a complete snapshot atomically under the writer lock for the selected manifest. `shimmer profile-load` SHALL read `manifest.tsv` lock-free from a single snapshot so concurrent shell startups never contend on locks. A reader MUST see an entire old or new snapshot, never a partial write.

#### Scenario: Concurrent startup and manifest compilation
- **WHEN** `shimmer profile-load` runs while the CLI publishes a replacement
- **THEN** `shimmer profile-load` verifies and emits against one complete snapshot without acquiring writer locks

#### Scenario: Concurrent profile-load invocations
- **WHEN** multiple shells invoke `shimmer profile-load` simultaneously
- **THEN** all invocations proceed without lock contention

#### Scenario: Interrupted or competing update
- **WHEN** CLI publication is interrupted before commit or a competing writer publishes a newer snapshot
- **THEN** the last valid snapshot remains readable and an outdated update cannot replace it

## REMOVED Requirements

### Requirement: Session Manifest Compilation
**Reason**: Replaced by `Manifest Snapshot Compilation`, removing the obsolete `load-manifest.sh` exclusion scenario after retiring the standalone loader in `v2`.
**Migration**: Remove references to `load-manifest.sh` exclusion; all managed `profile.d` scripts are recorded normally.

### Requirement: Manifest Self-Integrity Verification
**Reason**: Replaced by `Embedded Manifest Self-Integrity Verification`, dropping legacy `manifest.cksum`/`manifest.hash` sidecar reads and loader migration in `v2`.
**Migration**: Regenerate any pre-v1 sidecar manifest once with `shimmer cksum` or `shimmer apply`.

### Requirement: Anti-Laundering Execution Gating
**Reason**: `SHIMMER_INTEGRITY_MODE=auto-update` is retired in `v2` so `shimmer profile-load` operates strictly read-only without interactive TTY gating or manifest mutation at shell startup.
**Migration**: Run `shimmer cksum` (or `shimmer apply`) explicitly after updating profile scripts. If `SHIMMER_INTEGRITY_MODE=auto-update` remains set, `shimmer profile-load` warns to stderr and degrades to `warn`.

### Requirement: Session Initialization Output Stream
**Reason**: Replaced by `Profile-Load Output Stream`, retiring direct sourced execution of `load-manifest.sh` in favor of a single POSIX stream emitted by `shimmer profile-load`.
**Migration**: Use `. <(/path/to/shimmer profile-load)` (Bash 4+, Zsh, ksh93) or `eval "$(/path/to/shimmer profile-load)"` (POSIX `sh`, `dash`, `mksh`, `yash`, macOS Bash 3.2).

### Requirement: Modular Function Architecture and Session Teardown
**Reason**: The standalone sourced `profile.d/load-manifest.sh` loader is removed in `v2` and replaced by the `shimmer profile-load` CLI mode running in a child process.
**Migration**: Use `. <(/path/to/shimmer profile-load)` (or `eval "$(/path/to/shimmer profile-load)"`). Normal mode introduces no caller variables or functions; debug mode emits targeted teardown for its own scratch state.

### Requirement: Session Startup Profile Hooks
**Reason**: Replaced by `Profile-Load Startup Hooks`, removing standalone sourced-mode hook execution now that all startup runs through `shimmer profile-load`.
**Migration**: Keep `SHIMMER_PROFILE_PRE_COMMAND` and `SHIMMER_PROFILE_POST_COMMAND` configured; `shimmer profile-load` emits equivalent isolated subshell wrappers.

### Requirement: Explicit Manifest Directory Selection
**Reason**: Replaced by `Manifest Directory Resolution`, dropping legacy sidecar pair reads while adding explicit `--state-dir` support for `shimmer profile-load`.
**Migration**: Continue using `SHIMMER_MANIFEST_DIR` or pass `--state-dir` to both writers and `shimmer profile-load`.
