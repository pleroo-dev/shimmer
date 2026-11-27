# Spec Delta

## MODIFIED Requirements

### Requirement: Modular Function Architecture and Session Teardown

The `load-manifest.sh` script SHALL be structured as modular single-purpose
functions called by an internal driver. All internal functions, loop indices,
and scratch variables SHALL be strictly namespaced with the `_shimmer_` prefix.
Sourcing the loader MUST NOT leak internal state or unset unrelated generic
variables in the calling shell environment, explicitly cleaning up only
`_shimmer_*` functions and variables via `unset -f` and `unset` upon completion.
To minimize shell startup latency, determining filesystem metadata flags
SHALL avoid unnecessary per-session external subprocess probes.

#### Scenario: Script function encapsulation and teardown
- **WHEN** `load-manifest.sh` is sourced in an interactive or subshell session
- **THEN** internal `_shimmer_*` functions and temporary variables are unset upon completion, leaving no leaked state in the calling environment

#### Scenario: Preserving user environment variables on session teardown
- **WHEN** a shell session defines generic variables such as `_target`, `_arg`, or `_type` prior to sourcing `load-manifest.sh`
- **THEN** those user variables remain intact and defined after `load-manifest.sh` finishes execution

#### Scenario: Optimized stat flag detection
- **WHEN** `load-manifest.sh` is sourced repeatedly in interactive shell startups
- **THEN** it resolves stat format flags without executing redundant `stat` probe commands on every invocation
