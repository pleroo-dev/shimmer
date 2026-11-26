# Design

## Context

See `proposal.md` for background motivation. Currently, `shimmer` operates on a single `SOURCE_DIR` derived from either current working directory, repository parent directory (self-hosting), or explicit directory arguments. With the recent modular refactor, `bin/shimmer` is built via `scripts/build.sh` concatenating `lib/log.sh`, `lib/lock.sh`, `lib/opts.sh`, `lib/link.sh`, and `lib/manifest.sh`.

This design integrates persistent source directory management and runtime profile loading enhancements from `RLC-PDT-200912` while preserving our root repository layout (`bin/shimmer`, `profile.d/load-manifest.sh`, `lib/`) and modular compilation model.

## Goals / Non-Goals

**Goals:**
- Implement `lib/source.sh` to parse and mutate `${XDG_CONFIG_HOME}/shimmer/sources.list` (and legacy fallback) supporting `[sources]` and `[aliases]`, with `path`, `sequence`, and `prefix` attributes.
- Update `lib/opts.sh` to parse `dir add` and `dir rm`, while supporting `list` (and aliases `ls`, `l`, `dir list`) as top-level candidate and source listing.
- Reject bare positional directory arguments with an informative message guiding users toward `shimmer dir add`.
- Enable multi-source traversal in `lib/link.sh` processing all active sources ordered by `sequence`, applying `prefix` attributes to symlink names.
- Update `lib/manifest.sh` to write the standard `#type\treal_path\tspec_data\tlink_path` header row.
- Update `profile.d/load-manifest.sh` to sort verified scripts with `sort -Vf`, support eval stream output (`SHIMMER_OUTPUT=eval`), evaluate isolated subshell hooks (`SHIMMER_PROFILE_PRE_COMMAND`, `SHIMMER_PROFILE_POST_COMMAND`), and clean up internal state via `unset -f`.
- Provide `lib/debug/path-delta.sh` for compact `$PATH` observability.
- Maintain 100% test passing across modular unit tests and Bats integration tests.

**Non-Goals:**
- Building the containerized multi-shell Docker test matrix (`ci::docker`, `Dockerfile.ci`) — deferred to Phase 2.
- Moving files back into a nested `shimmer/` subdirectory; root layout is strictly preserved.
- Dynamic remote network source fetching or git cloning (sources are local filesystem directories).

## Decisions

### Decision 1: Dedicated Modular Library `lib/source.sh`

*Rationale*: Keeping persistent configuration parsing, entry validation, tilde expansion, and deduplication inside a separate module `lib/source.sh` cleanly separates source persistence from option parsing (`lib/opts.sh`) and symlink creation (`lib/link.sh`).

*Alternatives considered*:
- Inlining source logic into `lib/opts.sh`: Violates single-responsibility principle and clutters CLI argument parsing.
- Placing source management in an external helper executable: Increases disk lookup overhead and breaks standalone bundled distribution.

### Decision 2: Top-Level `list` (with `dir list` compatibility)

*Rationale*: The user prefers `shimmer list` (and aliases `ls`, `l`) over `dir list`. By standardizing `shimmer list` as the top-level command displaying configured source paths alongside discovered packages, users have a single discovery command. We also alias `shimmer dir list` to `shimmer list` for compatibility with scripts adhering to RLC specs.

*Alternatives considered*:
- Enforcing `shimmer dir list` exclusively: More verbose and contrary to user preference.
- Having `shimmer list` and `shimmer dir list` print disjoint sets without shared formatting: Inconsistent user experience.

### Decision 3: Multi-Source Traversal in `lib/link.sh` Ordered by Sequence

*Rationale*: Configured sources in `sources.list` carry an optional `sequence=<int>` attribute (default `50`). When linking packages, sources with lower sequence numbers are processed first. If a package exists across multiple sources, earlier sources take precedence for canonical link creation, while collision rules apply for colliding binary names. If a source directory is unmounted or missing, a warning is printed to `stderr` and remaining sources continue processing.

*Alternatives considered*:
- Aborting execution on any missing source: Fragile when using removable drives or optional mount points.
- Sorting purely alphabetically: Ignores explicit sequence prioritization requested by users.

### Decision 4: Eval Stream Mode and Function Cleanup in `load-manifest.sh`

*Rationale*: Sourcing `load-manifest.sh` directly runs scripts in the caller's shell, but invoking `eval "$(load-manifest.sh)"` or `SHIMMER_OUTPUT=eval` allows startup managers to capture the exact script sourcing statements (`. "$real_path"`). In both modes, unsetting all `_shimmer_*` functions and scratch variables ensures zero shell environment pollution.

*Alternatives considered*:
- Requiring separate scripts for direct sourcing vs eval: Duplicates verification and integrity checking logic.

### Decision 5: Path Delta Utility in `lib/debug/path-delta.sh`

*Rationale*: Sourced profile scripts frequently alter `$PATH`. Providing `lib/debug/path-delta.sh` to compute the set difference and ordering changes between `SHIMMER_PRE_PATH` and post-execution `$PATH` gives instant, compact observability (`~PATH +/new/bin -/old/bin <first> <-> <second>`) during development and startup profiling.

*Alternatives considered*:
- Embedding delta calculation directly in `load-manifest.sh`: Adds shell execution overhead to the critical session startup path. Keeping it in a separate helper invoked only when debug profiling is requested maintains minimal startup latency.

## Risks / Trade-offs

- **[Risk] Breaking existing scripts passing directory arguments directly** → *Mitigation*: When bare positional directories are detected, emit an explicit, actionable error message: `Positional directory arguments are no longer supported. Please use 'shimmer dir add <path>'`.
- **[Risk] Sourcing hooks causing unintended side effects** → *Mitigation*: Hooks (`SHIMMER_PROFILE_PRE_COMMAND`, `SHIMMER_PROFILE_POST_COMMAND`) are executed in isolated subshells `( eval "$cmd" )` so environment mutations inside hooks do not leak into the parent shell session.
- **[Risk] Missing `sort -Vf` on minimal POSIX platforms** → *Mitigation*: If `sort -V` is unsupported on a specific platform, standard lexical sort (`sort -f`) serves as a fallback.
