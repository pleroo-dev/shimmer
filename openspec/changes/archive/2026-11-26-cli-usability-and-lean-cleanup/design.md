# Design

## Context

See `proposal.md` for motivation. Phase 1 resolved locking, symlink collision cleanup, and core integrity. Phase 2 refines command-line argument handling, eliminates interactive shell variable leakage in `load-manifest.sh`, and deletes dead code in `lib/log.sh` and `lib/source.sh`.

## Goals / Non-Goals

**Goals:**
- Preserve whitespace and quoting in `dir add` and `dir rm` paths.
- Unify `--mode=dir <subcommand>` with `shimmer dir <subcommand>`.
- Allow any category name even if an identically named directory exists in the working directory.
- Namespace all temporary variables in `load-manifest.sh` to prevent unsetting user environment variables on session startup.
- Remove dead code (-65 lines).

**Non-Goals:**
- Introducing external parsers or changing the fundamental POSIX shell architecture.

## Decisions

### Decision 1: Safe Quoted Argument Handling for Subcommands
- **Choice**: In `lib/opts.sh`, preserve positional arguments in an `eval`-safe representation (`CMD__DIR_REST`) or array expansion rather than collapsing into unquoted `CMD__DIR_ARGS="$*"`. In `scripts/build.sh`, evaluate the preserved arguments before calling `source__add` or `source__remove`.
- **Rationale**: Expanding unquoted `$CMD__DIR_ARGS` causes paths with spaces (`"/path with spaces"`) to split into multiple nonexistent arguments.
- **Alternatives Considered**:
  - Delimiting by commas or colons: Non-standard and conflicts with path syntax.

### Decision 2: Subcommand Resolution in `--mode=dir`
- **Choice**: In `opts__normalize`, when `_raw_mode` resolves to `dir` and `CMD__DIR_ACTION` is unset, check the first argument in `${REST}`. If it matches `add | a | remove | rm | r | list | ls | l`, set `CMD__DIR_ACTION` accordingly and shift.
- **Rationale**: Allows both `shimmer dir add ...` and `shimmer --mode=dir add ...` to behave identically.

### Decision 3: Narrow Path Argument Rejection to Path Syntax
- **Choice**: In `opts__normalize`, only reject positional arguments if they look like filesystem paths (matching `/* | ./* | ../* | '~'/*`).
- **Rationale**: Testing `test -d "${_arg}"` falsely flags valid custom categories (such as `share`, `man`, `doc`) if a local folder with that name exists in the caller's working directory.

### Decision 4: Strict `_shimmer_` Variable Namespacing in `load-manifest.sh`
- **Choice**: Rename all loop indices and scratch variables (`_arg`, `_type`, `_target`, `_bname`, `_rel`, `_dur`, `_meta`, `_rest`, etc.) to `_shimmer_*`.
- **Rationale**: When `load-manifest.sh` is sourced in `.bashrc` or `.zshrc`, the final `unset` statements must only clean up `_shimmer_*` variables, never destroying user environment variables.

### Decision 5: Dead Code Elimination
- **Choice**: Remove unused `LOG__LEVEL_*` constants and `log__msg()` in `lib/log.sh`. Remove unused `[aliases]` parsing into `SOURCE__ACTIVE_ALIASES` and unused `source__resolve_all()` in `lib/source.sh`.
- **Rationale**: Reduces line count and maintenance burden without any loss of functionality.

## Risks / Trade-offs

- **[Risk]** Existing scripts relying on legacy `source__resolve_all` unit helper.
  → **Mitigation**: `source__list` and `source__read` provide all necessary public introspection; unit tests are updated.
