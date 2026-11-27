# Spec Delta

## MODIFIED Requirements

### Requirement: Session Initialization Output Stream

`load-manifest.sh` SHALL support emitting shell sourcing statements to standard
output when executed directly as a script or when `SHIMMER_OUTPUT=eval` is set,
outputting verified `profile.d` scripts as `. "$real_path"` in natural version-sorted
order suitable for evaluation via `eval "$( ... )"`. Sourcing detection SHALL
evaluate `ZSH_EVAL_CONTEXT` under Zsh, `BASH_SOURCE` under Bash, and SHALL inspect
`${0##*/}` against the script name under POSIX `sh`, `dash`, and `ash` to ensure that
sourcing the loader in standard POSIX shells executes profile scripts directly.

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
