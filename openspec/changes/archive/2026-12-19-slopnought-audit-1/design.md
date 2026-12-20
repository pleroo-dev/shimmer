# Design

## Context

See [proposal.md](proposal.md) for motivation. Current state:

- `lib/link.sh` (`link__apply`, lines 255–545) is a single ~290-line subshell function combining sequence padding, multi-source candidate discovery, external collision detection, destination planning, duplicate-destination preflight, stale symlink pruning, and link installation with warning emission.
- `profile.d/load-manifest.sh` (544 lines) defines helper functions at the top (`_shimmer_capture`, `_shimmer_publish`, `_shimmer_clear_snapshot`, `_shimmer_teardown`, `_shimmer_stat_meta`, `_shimmer_now`, `_shimmer_diff`, `_shimmer_quote_word`), while invocation detection, auto-update gating, manifest verification, queue sorting/dispatch, direct sourcing, eval-stream emission, and summary printing all execute inline at top level.

Hard constraints:

- Strict POSIX `sh` compliance (no arrays, no `local`, bracketless `test`), verified across `bash`, `dash`, `ksh`, and `yash`.
- `profile.d/load-manifest.sh` must remain standalone and zero-dependency (cannot source `lib/*.sh`).
- Deterministic bundling of `bin/shimmer` via `scripts/build.sh`.

## Goals / Non-Goals

**Goals:**

- Decompose `link__apply` into readable, single-responsibility `_link__*` phase helpers while keeping `link__apply` as a ~40-line orchestrator.
- Structure `profile.d/load-manifest.sh` into cohesive `_shimmer_*` functions driven by `_shimmer_run`, with a single top-level `_shimmer_teardown` exit wrapper matching `openspec/specs/runtime-integrity/spec.md`.
- Preserve 100% of observable behavior (stdout, stderr, exit codes, symlink layout, manifest format, eval-stream output, and direct-sourcing semantics).
- Verify cleanly across all four POSIX shell shards in `mise run ci::docker`.

**Non-Goals:**

- Changing public function signatures, CLI options, warning formats, or manifest v1 structure.
- Refactoring `lib/main.sh`, `lib/source.sh`, `lib/manifest.sh`, `lib/refactor.sh`, `lib/lock.sh`, or `scripts/`.
- Introducing subshells or extra external forks on the `profile.d/load-manifest.sh` startup hot path.

## Decisions

### D1: `link__apply` phase decomposition inside its existing subshell boundary

Keep `link__apply() ( ... )` as a subshell so extracted phase helpers share subshell-local variables (`_configured_sources`, `_ownership_sources`, `_prior_links`, `_pad_width`, `_candidate_files`, `_candidate_basenames`, `_plan`, `_all_collisions`, `_all_external_warnings`) without leaking state to callers or adding temp files/forks.

Extracted helpers in `lib/link.sh`:

1. `_link__pad_width` — computes `_pad_width` (minimum `2`) from `_configured_sources`.
2. `_link__discover_candidates` — scans root-level and non-hidden/non-underscore package subdirectories for one category, honoring `LINK__OVERLAY_DIR`/`LINK__OVERLAY_STAGE` and `_link__check_plan_path`, populating `_candidate_files` and `_candidate_basenames`.
3. `_link__detect_external_collisions` — identifies unmanaged entries at bare destinations for non-`profile.d` categories and appends formatted warnings to `_all_external_warnings`.
4. `_link__plan_category` — computes destination link names for `profile.d`, custom-prefixed, and default/fallback categories, validates link names and unmanaged destinations, appends `<dest>\t<src>` rows to `_plan`, and records internal collisions in `_all_collisions`.
5. `_link__validate_plan` — runs the `awk` duplicate-destination conflict check on `_plan`.
6. `_link__prune_stale` — removes owned symlinks in target categories absent from `_plan`.
7. `_link__install_plan` — creates target subdirectories, computes relative targets, re-verifies ownership before replacing existing links, installs symlinks, and emits external then internal collision warnings to `stderr`.

*Alternative considered:* Passing all intermediate tables via stdout between helpers. Rejected because multi-line tab-delimited candidate lists with trailing newlines would require extra subshells (`$(...)`) and brittle newline handling.

### D2: `profile.d/load-manifest.sh` modular driver with single-point teardown

Extract cohesive `_shimmer_*` functions (all executing in the caller's shell scope, preserving existing subshell semantics only on `_shimmer_publish` and `_shimmer_quote_word`):

1. `_shimmer_detect_invocation` — resolves `_shimmer_eval_mode` and `_shimmer_is_sourced` from `SHIMMER_OUTPUT`, `"$@"`, and top-level caller `"$0"` (passed explicitly so `zsh` `FUNCTION_ARGZERO` cannot mask the caller script name).
2. `_shimmer_init_state` — initializes manifest paths, integrity/debug modes, high-resolution clock probe, and stat cache variables.
3. `_shimmer_gate_auto_update` — enforces interactive TTY / `SHIMMER_CI=1` and writability checks, degrading `auto-update` to `warn` when unauthorized or unwritable.
4. `_shimmer_verify_entries` — iterates snapshot rows, verifies signatures, handles `halt`/`skip`/`warn`/`auto-update` and missing files, populates `_shimmer_updated_manifest` and `_shimmer_queue`, publishes updates if changed, and clears the snapshot.
5. `_shimmer_emit_eval_entry` — emits quoted eval-stream pre-hook, `. target`, and post-hook wrappers for a single profile entry.
6. `_shimmer_source_entry` — executes pre-hook, optional `paused` prompt via `/dev/tty` or `<&3`, sources `. "${_shimmer_target}"` directly in the calling shell with optional `timed` telemetry, and executes post-hook.
7. `_shimmer_process_queue` — sorts `_shimmer_queue` via `sort -Vf` (falling back to `sort -f`), deduplicates canonical targets, and dispatches each entry to `_shimmer_emit_eval_entry` or `_shimmer_source_entry` while preserving `done 3<&0 <<EOF`.
8. `_shimmer_emit_summary` — outputs debug timing totals and `updated`/`skipped`/`mismatches` notices to `stderr`.
9. `_shimmer_run` — orchestrates invocation detection, state initialization, capture/tamper halt, auto-update gating, entry verification, queue processing, and summary output.

Top-level execution wrapper:

```sh
_shimmer_rc=0
_shimmer_run "$0" "$@" || _shimmer_rc=$?
_shimmer_teardown
if test "${_shimmer_rc}" -ne 0; then
  unset _shimmer_rc
  return 1 2>/dev/null || exit 1
fi
unset _shimmer_rc
```

`_shimmer_teardown` explicitly unsets every `_shimmer_*` variable and every `_shimmer_*` function (including all new helpers and `_shimmer_run`, unsetting `_shimmer_teardown` last).

*Alternative considered:* Leaving `set -e`/early `return` teardown calls duplicated inside each helper. Rejected because centralizing teardown behind `_shimmer_run` eliminates exit-path drift permanently.

### D3: ShellCheck directives and `# SYNC CONTRACT:` preservation

Preserve all three `# SYNC CONTRACT:` annotations verbatim (`_shimmer_capture`, `_shimmer_publish`, `_shimmer_stat_meta`) and add concise inline rationale comments on the remaining bare `# shellcheck disable` directives inside `lib/link.sh` and `profile.d/load-manifest.sh`.

## Risks / Trade-offs

- **Sourcing `. "${_shimmer_target}"` inside a POSIX function (`_shimmer_source_entry`)** → In POSIX `sh` and `ksh93`, POSIX-style `fname() { ... }` shares caller global scope (unlike ksh-keyword `function fname`), and `return` inside a sourced file exits the sourced file rather than the enclosing function. Mitigation: validate across all four Docker matrix shards (`bash`, `dash`, `ksh`, `yash`).
- **`zsh` `FUNCTION_ARGZERO` masking `$0` inside `_shimmer_detect_invocation`** → Pass top-level `"$0"` explicitly into `_shimmer_run "$0" "$@"` and retain the `ZSH_EVAL_CONTEXT` `*:file*` check.
- **FD 3 (`3<&0`) inheritance across `_shimmer_process_queue` → `_shimmer_source_entry`** → FD 3 attached to `while ... done 3<&0 <<EOF` is inherited by functions called inside the loop; verify with the `paused` Bats test across all four matrix shells.
- **Teardown drift from new `_shimmer_*` function names** → Expand `test/integration/04_manifest_loader.bats` to assert zero remaining `_shimmer_*` variables and functions across normal completion, tamper halt, integrity `halt`, and `paused` cancellation paths.

## Migration Plan

Behavior-preserving internal refactor with no user migration required. Rebuild `bin/shimmer` with `mise run build`, verify via `mise run ci` and `mise run ci::docker`, and roll back cleanly via `git revert` if any shell portability issue arises.
