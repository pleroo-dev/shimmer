# Spec Delta

## MODIFIED Requirements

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
