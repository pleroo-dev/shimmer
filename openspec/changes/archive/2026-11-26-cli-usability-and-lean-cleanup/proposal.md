# Proposal

## Why

While Phase 1 addressed core concurrency and state consistency, several usability limitations and dead code remnants remain from the initial ponytail audit:
1. `shimmer dir add` and `shimmer dir rm` break when paths contain whitespace because arguments are collapsed and expanded unquoted.
2. Specifying `--mode=dir` on the command line fails when followed by subcommands (`add`, `rm`, `list`).
3. Passing custom category operands (such as `share` or `docs`) is rejected whenever a directory with the same name happens to exist in the user's working directory.
4. `load-manifest.sh` unsets common generic variable names (`_arg`, `_type`, `_target`, `_bname`, `_rel`, `_dur`) on session exit, accidentally wiping out user shell variables when sourced.
5. `lib/log.sh` and `lib/source.sh` contain unused log level constants, a dead logger function, and unused alias parsing logic.

Resolving these issues ensures a robust CLI user experience, safe shell integration, and a lean codebase.

## What Changes

- **Quoted Path Preservation**: Preserve argument boundaries for `dir add` and `dir rm` so directories containing spaces are handled correctly without splitting.
- **Unify `--mode=dir` Subcommand Parsing**: Allow `--mode=dir add ...`, `--mode=dir rm ...`, and `--mode=dir list` in addition to leading `shimmer dir ...`.
- **Targeted Directory Argument Validation**: Only reject positional arguments as unsupported source directories if they look like file paths (containing `/`, `./`, `../`, or `~/`), allowing valid category names even if an identically-named directory exists in the working directory.
- **Namespaced Variable Teardown**: Prefix all temporary scratch and loop variables in `load-manifest.sh` with `_shimmer_`, preventing collision with or unsetting of user shell variables upon session teardown.
- **Lean Code Pruning**: Remove dead `LOG__LEVEL_*` constants, unused `log__msg()`, dead `[aliases]` parsing, and unused `source__resolve_all()` helper from the codebase.

## Capabilities

### New Capabilities
None.

### Modified Capabilities
- `symlink-distribution`: Enhance CLI option parsing to support `--mode=dir` with subcommands, preserve whitespace in directory arguments, and avoid false-positive directory argument rejection for categories.
- `runtime-integrity`: Enforce strict `_shimmer_` prefix namespacing on all internal variables in `load-manifest.sh` during execution and cleanup.

## Impact

- Affected files: `lib/opts.sh`, `lib/log.sh`, `lib/source.sh`, `scripts/build.sh`, `profile.d/load-manifest.sh`, and `bin/shimmer`.
- Test suites: Updated unit and integration tests covering argument parsing, whitespace handling, and variable namespacing.
- Net code reduction: Approximately 65 lines of dead code removed.
