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
beginning with a commented column header row `#type\treal_path\tspec_data\tlink_path`,
recording canonical realpaths and composite signatures (`mtime:size:[checksum]`) for
all `profile.d` scripts and `bin` executables, omitting checksums when file size exceeds
`--max-cksum`, and excluding `load-manifest.sh` from the recorded entries.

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

### Requirement: Manifest Self-Integrity Verification

`shimmer` SHALL persist a sidecar checksum file at
`${SHIMMER_MANIFEST_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}/shimmer}/manifest.cksum`.
As step zero of execution, `load-manifest.sh` SHALL verify the checksum of
`manifest.tsv` against this file and MUST halt session startup immediately if
tampering or mismatch is detected, regardless of the configured
`SHIMMER_INTEGRITY_MODE`.

#### Scenario: Clean self-integrity check
- **WHEN** `load-manifest.sh` is sourced and `manifest.tsv` matches `manifest.cksum`
- **THEN** it proceeds to downstream target validation and script sourcing

#### Scenario: Tamper detected on manifest
- **WHEN** `manifest.tsv` has been modified and its checksum differs from `manifest.cksum`
- **THEN** execution halts immediately with an error emitted to `stderr`, and no further profile scripts or downstream logic are executed

### Requirement: Session Startup Integrity Enforcement

Sourcing `load-manifest.sh` SHALL verify recorded signatures in `manifest.tsv`
against current target files, govern execution according to
`SHIMMER_INTEGRITY_MODE` (`halt`, `skip`, `warn`, or `auto-update`), and evaluate
verified `profile.d` scripts ordered by natural version sort (`sort -Vf`) on
their recorded `link_path`.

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

### Requirement: Anti-Laundering Execution Gating

Automatic checksum updates in `manifest.tsv` SHALL be gated to prevent silent
cksum laundering by automated background processes, and SHALL verify write
permissions for both `manifest.tsv` and `manifest.cksum` before modifying
manifest state.

#### Scenario: Auto-update in interactive session
- **WHEN** `SHIMMER_INTEGRITY_MODE=auto-update` and an interactive TTY is attached
- **THEN** cksum updates are permitted and written to `manifest.tsv` and `manifest.cksum`

#### Scenario: Auto-update in CI environment
- **WHEN** `SHIMMER_INTEGRITY_MODE=auto-update` and `SHIMMER_CI=1` is set
- **THEN** cksum updates are permitted without an interactive TTY

#### Scenario: Auto-update in non-interactive background session
- **WHEN** `SHIMMER_INTEGRITY_MODE=auto-update` without an interactive TTY or CI flag
- **THEN** `auto-update` degrades to `warn` mode and does not modify `manifest.tsv`

#### Scenario: Auto-update with unwritable checksum sidecar
- **WHEN** `SHIMMER_INTEGRITY_MODE=auto-update` is authorized but `manifest.cksum` is not writable
- **THEN** `auto-update` degrades to `warn` mode and leaves `manifest.tsv` unmodified

### Requirement: Startup Debug Telemetry and Step Debugging

`load-manifest.sh` SHALL support debug instrumentation via `SHIMMER_DEBUG_MODE`
for script execution timing (`timed`, with legacy alias `time`) and interactive step stepping (`paused`, with legacy alias `stutter`).

#### Scenario: Timed mode telemetry
- **WHEN** `SHIMMER_DEBUG_MODE=timed` (or legacy alias `time`) is set prior to sourcing `load-manifest.sh`
- **THEN** each sourced script outputs a single telemetry line containing its elapsed duration, abbreviated checksum, and relative package path, followed by an overall summary line

#### Scenario: Paused mode step pausing
- **WHEN** `SHIMMER_DEBUG_MODE=paused` (or legacy alias `stutter`) is set prior to sourcing `load-manifest.sh`
- **THEN** each script outputs telemetry and prompts `continue paused? [Y]` on `stderr`, proceeding only on `Y`, `y`, or Enter

### Requirement: Session Initialization Output Stream

`load-manifest.sh` SHALL support emitting shell sourcing statements to stdout
when executed directly or when `SHIMMER_OUTPUT=eval` is set, outputting verified
`profile.d` scripts as `. "$real_path"` in natural version-sorted order (`sort -Vf`).
When sourced under Zsh (`ZSH_EVAL_CONTEXT`), Bash (`BASH_SOURCE`), or standard
POSIX shells (`${0##*/}` not ending in `load-manifest.sh`), verified profile
scripts SHALL be sourced directly into the calling shell.

#### Scenario: Emitting eval stream for verified profile scripts
- **WHEN** `load-manifest.sh` is executed directly or with `SHIMMER_OUTPUT=eval` and all signatures match
- **THEN** it outputs `. "$real_path"` commands in natural version-sorted order to standard output and exits 0

#### Scenario: Halting eval stream on integrity failure
- **WHEN** `SHIMMER_INTEGRITY_MODE=halt` and a signature mismatch occurs in eval mode
- **THEN** an error message is emitted to `stderr`, a failure return statement is emitted to `stdout`, and the process exits non-zero

#### Scenario: Skipping mismatched scripts in eval stream
- **WHEN** `SHIMMER_INTEGRITY_MODE=skip` and a signature mismatch occurs in eval mode
- **THEN** the mismatched script is omitted from the emitted `stdout` stream while verified scripts are emitted in sorted order

#### Scenario: Direct sourcing under POSIX sh and dash
- **WHEN** `. "${TARGET_DIR}/profile.d/shimmer--load-manifest.sh"` is executed in `/bin/sh` or `/bin/dash` where `BASH_VERSION` and `ZSH_VERSION` are unset
- **THEN** verified profile scripts are sourced directly into the calling shell rather than outputting eval statements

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
