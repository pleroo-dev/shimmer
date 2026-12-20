# Design

## Context

See [proposal.md](file:///home/agent/workspace/shimmer/openspec/changes/slopnought-audit-0/proposal.md) for motivation and scope, and `specs/` for updated behavioral contracts. This change implements Tracks 1, 2, and 4 from `/slopnought-audit`, while deliberately deferring Track 3 (decomposing `link__apply` and turning `profile.d/load-manifest.sh` into a top-to-bottom modular driver) into a separate readability-focused change.

## Goals / Non-Goals

**Goals:**
- Fix the 3 behavioral bugs (`shimmer remove` ignoring `sources.list`, `paused`-cancel variable/function leaks, and dead `time`/`stutter` debug aliases).
- Eliminate wildcard globbing in `link__list` and predictable `/tmp` naming in `scripts/curate-shell-manifest.sh`.
- Promote shared link helpers to public API, remove 3x duplicated ownership logic and intra-module copy-paste, and document standalone twin-copy sync contracts.
- Remove dead vendored `scripts/shdoc`, unused variables, and stale docstrings/spec drift.
- Add targeted unit and integration tests for every bug fix and hardening change.

**Non-Goals:**
- Splitting `link__apply` (310 lines) into phase helpers or restructuring `profile.d/load-manifest.sh` around a driver (deferred to a separate Track 3 change).
- Escaping `:` and `,` delimiters in `refactor__parse_items`.
- Bumping the Contract epoch to `v2` (pre-public cleanup targeting `v1.202612.1`).

## Decisions

### 1. Explicit source-dir flag (`CMD__SOURCE_DIR_EXPLICIT`) for `link__remove`
`opts__normalize` always sets `CMD__SOURCE_DIR` (falling back to `bin/..` or `${PWD}`), causing `link__remove` to treat every CLI invocation as single-root scoped and ignore `sources.list`.
- Add `CMD__SOURCE_DIR_EXPLICIT=0|1` in `lib/opts.sh`, set to `1` only when `OPT_SOURCE_DIR` or `SHIMMER_SOURCE_DIR` is non-empty.
- In `lib/main.sh`, pass `${CMD__SOURCE_DIR}` to `link__remove` only when `CMD__SOURCE_DIR_EXPLICIT=1` (otherwise pass `""` so `link__remove` calls `link__get_sources` / `_link__get_sources` across all configured roots).
- Wait: when `sources.list` is empty and no explicit `--source-dir` was set, pass `${CMD__SOURCE_DIR}` as a separate fallback arg (or let `link__remove` accept `($1=explicit_or_fallback, $2=target, $3=cats)` using `_link__get_sources "${_src_dir}"` when `explicit=0` and scoping to `$1` when `explicit=1`). Using an optional 4th argument `_explicit="${4:-0}"` preserves backwards compatibility for existing unit tests calling `link__remove "${SANDBOX}" "${TEST_DIR}/target" "bin profile.d"`.
- *Alternative considered*: Leaving `CMD__SOURCE_DIR` empty on fallback (would require duplicating fallback resolution in `link__apply`, `link__list`, and `manifest__compile`).

### 2. Promote shared link helpers to public API
- Promote `_link__resolve_hop` → `link__resolve_hop`, `_link__check_category` → `link__check_category`, and `_link__is_owned` → `link__is_owned` in `lib/link.sh`.
- Update callers in `lib/link.sh`, `lib/manifest.sh`, and `lib/refactor.sh` so there are zero cross-module calls to private `_link__*` functions and zero duplicated hop/real ownership loops.

### 3. Unified `_shimmer_teardown` and strict `SHIMMER_DEBUG_MODE`
- In `profile.d/load-manifest.sh`, replace the four duplicated `unset` / `unset -f` blocks (`capture` failure, `halt` mismatch, `paused` cancel, normal exit) with a single `_shimmer_teardown` function that cleans up `_shimmer_snapshot` (if set), unsets every `_shimmer_*` variable and helper function (dropping obsolete names `_shimmer_max_cksum` and `_shimmer_sort_args`), and unsets itself last (`unset -f _shimmer_teardown`).
- Change `SHIMMER_DEBUG_MODE` normalization to:

  ```sh
  case "${SHIMMER_DEBUG_MODE:-}" in
    timed) _shimmer_debug="timed" ;;
    paused) _shimmer_debug="paused" ;;
    *) _shimmer_debug="" ;;
  esac
  ```

  so unsupported values (including retired `time` and `stutter`) behave cleanly as disabled with no telemetry or prompts.

### 4. Intra-module deduplication and twin-copy sync contracts
- Extract `_opts__parse_dir_action` in `lib/opts.sh` to share the `add|a`, `remove|rm|r`, `list|ls|l` `case` block between leading `dir` and `--mode=dir`.
- Extract `_refactor__link_category` in `lib/refactor.sh` to share the `bin` and `profile.d` overlay install loops.
- Keep `_link__default_prefix` delegating directly to `source__default_prefix` when loaded, with a minimal inline fallback noted for standalone `lib/link.sh` unit tests.
- Add explicit symmetric `# SYNC CONTRACT:` comments tying together the intentionally standalone copies between `lib/` and `profile.d/load-manifest.sh`:
  - `_manifest__stat_meta` ↔ `_shimmer_stat_meta`
  - `lib/lock.sh` (`.manifest.tsv.shimmer-lock.d.guard`) ↔ `_shimmer_publish`
  - `manifest__ownership` ↔ `_shimmer_capture`

### 5. Dead-code removal and script hygiene
- Delete `scripts/shdoc` (27 KB) and drop `shdoc` from `developer-tooling` and `shell-standards` specs.
- Remove unused `has_delta` and `reorder_count` in `lib/debug/path-delta.sh`.
- Update `scripts/curate-shell-manifest.sh` to use `TMP="$(mktemp /tmp/manifest.curated.XXXXXX)"` with `trap 'rm -f "${TMP}"' EXIT` and bracketless `test` conditionals.
- Add `.ryl_cache/` to `.gitignore`, fix stale docstrings/help (`lib/manifest.sh`, `lib/opts.sh` example), and add inline rationale on `# shellcheck disable=SC2034` lines.

## Risks / Trade-offs

- **Multi-source `shimmer remove` now removes links from all configured sources when `--source-dir` is omitted** → Matches the documented `symlink-distribution` contract and mirrors `shimmer apply`; users wanting single-root removal pass `--source-dir` or `SHIMMER_SOURCE_DIR`.
- **Retiring `time`/`stutter` aliases drops old names** → Approved as pre-public cleanup; no external consumers exist, and unrecognized values degrade safely to no-op.
- **Standalone `load-manifest.sh` retains duplicated `stat_meta`/lock/header logic** → Required so shell startup has zero runtime dependency on `bin/shimmer`; mitigated by explicit `# SYNC CONTRACT:` comments.
