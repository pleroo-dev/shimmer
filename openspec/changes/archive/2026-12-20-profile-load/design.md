# Design

## Context

See `proposal.md` for motivation and breaking scope. Today, session startup runs through a standalone 591-line script (`profile.d/load-manifest.sh`) that is sourced directly into the user's shell. Because it is not bundled into `bin/shimmer`, it duplicates three pieces of logic maintained elsewhere via `# SYNC CONTRACT` comments:

- `#shimmer-manifest-v1` header and payload checksum verification (`lib/manifest.sh`: `manifest__ownership`)
- `stat` flag probing and numeric `mtime:size` validation (`lib/manifest.sh`: `_manifest__stat_meta`)
- `.guard` compare-and-publish lock protocol (`lib/lock.sh`: `lock__path`, `_lock__guard`)

Running `profile.d/load-manifest.sh` directly inside the user's shell also forces `_shimmer_*` namespacing across every local variable and helper plus a large teardown list, while `lib/link.sh` and `lib/manifest.sh` carry special cases to name it `shimmer--load-manifest.sh` and exclude it from `manifest.tsv`.

In `lib/main.sh`, only `list` and `dir list` bypass `_main__lock_resources`; all other modes acquire exclusive non-blocking writer locks. In `lib/opts.sh`, positional operands for non-`dir`/non-`refactor` modes are treated as categories and bare directory paths containing `/` are rejected.

## Goals / Non-Goals

**Goals:**

- Consolidate startup verification and emission into a single `lib/profile_load.sh` module bundled into `bin/shimmer` before `main`.
- Reuse `manifest.sh` snapshot verification and `_manifest__stat_meta` directly, removing all three `# SYNC CONTRACT` comments.
- Keep `shimmer profile-load` strictly read-only and lock-free so concurrent shell startups never contend.
- Emit pure, minimal POSIX shell statements compatible with both `. <(/path/to/shimmer profile-load)` and `eval "$(/path/to/shimmer profile-load)"`.
- Support literal, glob-safe positional `[FILTER...]` operands for targeted debugging without expanding against `$PWD`.
- Retire `auto-update` and legacy `manifest.cksum`/`manifest.hash` fallback cleanly in a `v2` contract bump.

**Non-Goals:**

- Preserving a deprecation wrapper at `profile.d/load-manifest.sh` or continuing to ship it as a release asset.
- Supporting automatic manifest writes during shell startup (re-checksumming stays in `shimmer cksum` and `shimmer apply`).
- Changing the `#shimmer-manifest-v1` wire format itself (`manifest.tsv` remains compatible with existing v1 snapshots).
- Adding new CLI flags beyond `--mode=profile-load` and existing `--state-dir` / `SHIMMER_*` environment variables.

## Decisions

### 1. Shared snapshot verification helper in `lib/manifest.sh`

Extract `manifest__verify_snapshot` in `lib/manifest.sh` to copy `manifest.tsv` into a temporary snapshot file, validate the `#shimmer-manifest-v1\t<cksum>` header, verify the `cksum` of lines 2..EOF, verify line 2 equals `#type\treal_path\tspec_data\tlink_path`, and verify line 3 starts with `#target\t`. Both `manifest__ownership` (which additionally asserts exact `#target\t<target>`) and `profile_load__run` call it, and callers clean up the snapshot on return/trap.

- *Alternative considered*: Keep separate verification logic in `lib/profile_load.sh`. Rejected because it would recreate the exact sync drift this change eliminates.
- *Alternative considered*: Continue reading `manifest.cksum`/`manifest.hash` legacy pairs. Rejected because `v2` is already a contract bump and dropping legacy reads simplifies verification to a single format.

### 2. New `lib/profile_load.sh` module and bundle order

Place the implementation in `lib/profile_load.sh` exposing `profile_load__run` (paired with `test/unit/lib/profile_load.bats`) and insert `profile_load` before `main` in `scripts/build.sh` (`for mod in log lock source refactor opts link manifest profile_load main`).

```text
  calling shell:  . <(/path/to/shimmer profile-load [FILTER...])
              or: eval "$(/path/to/shimmer profile-load [FILTER...])"
                        |
                        v
        +-------------------------------------------+
        | bin/shimmer (lib/profile_load.sh)         |
        | lock-free, strictly read-only             |
        +-------------------------------------------+
          | 1. Check manifest.tsv exists (else exit 0)
          | 2. manifest__verify_snapshot (full file)
          | 3. Check SHIMMER_INTEGRITY_MODE (warn if auto-update)
          | 4. Verify matched P entries (or all P+B if unfiltered)
          | 5. Sort eligible P entries (sort -Vf / sort -f)
          |    and dedupe canonical real_path
          +--> stderr: tamper / mismatch / skip / warn / deprecation
          +--> stdout: flat POSIX shell statements
```

- *Alternative considered*: Add `profile-load` functions directly into `lib/manifest.sh`. Rejected to keep manifest compilation (`manifest.sh`) separate from startup stream generation and filtering (`profile_load.sh`), matching the existing module-per-domain layout and unit test pairing.

### 3. Lock-free dispatch in `lib/main.sh`

Handle `profile-load` in the early read-only branch of `main()` alongside `list` and `dir list`, calling `profile_load__run "${CMD__STATE_DIR}" "${CMD__PROFILE_FILTERS}"` and returning its exit status without calling `link__canonical_dir "${CMD__TARGET_DIR}"` or `_main__lock_resources`.

- *Rationale*: Two terminals opening concurrently must never fail with an active lock error, and `profile-load` does not require a target directory to exist on disk.

### 4. Filter operand capture and matching semantics

In `lib/opts.sh`, recognize `profile-load` as both a leading verb and `--mode=profile-load`, skip the bare-directory-path rejection for `profile-load` mode, and serialize positional operands safely into `CMD__PROFILE_FILTERS` (one single-quoted word per argument, matching how `CMD__DIR_REST` preserves spaces and wildcards) without triggering shell glob expansion against `$PWD`.

In `lib/profile_load.sh`, evaluate each profile entry's link basename (`${_rel#profile.d/}`) against each filter:

- If the filter contains `*`, `?`, or `[`, match with `case "${_basename}" in ${_pattern}) ... ;; esac` (glob preserved via `set -f` when building/iterating arguments; note POSIX `case` performs pattern matching on unquoted pattern variables even under `set -f`, and does not perform pathname expansion).
- Otherwise, match as a prefix (`${_filter}*`) so `00` matches `00--home--foo--env.sh` without falsely matching `50--home--pkg--port8000.sh`.
- Multiple filters use logical OR.
- Filtering still preserves natural `sort -Vf` (`sort -f` fallback) order and canonical `real_path` deduplication.

When one or more filters are supplied, per-entry signature verification runs only on matched `P` entries (manifest self-integrity always checks the full snapshot). When no filters are supplied, all `P` and `B` entries are verified as before.

- *Alternative considered*: Always verify all `P` and `B` entries even when filtered. Rejected because targeted debugging (`profile-load 00`) should stay fast and remain usable when an unrelated `50--*` script or `bin/` file is mid-edit under `halt` mode.

### 5. Retiring `auto-update`

Accept `halt`, `skip`, and `warn` (default) for `SHIMMER_INTEGRITY_MODE`. If `auto-update` is set, write a deprecation notice to stderr directing the user to run `shimmer cksum` and set mode to `warn`. Remove TTY detection, `SHIMMER_CI`, root writability checks, and `.guard` publish logic from startup entirely.

- *Rationale*: Under `. <(/path/to/shimmer profile-load)` or `eval "$(...)"`, `shimmer` runs as a non-interactive child process whose stdout is a FIFO/pipe, so the existing `$-` + `test -t 0 && test -t 1` gate would always fail anyway. Retiring `auto-update` removes complexity and makes startup strictly side-effect-free.

### 6. Emitted POSIX stream format and teardown

Emit flat POSIX statements (no `while read <<EOF` loop in the calling shell):

- **Tamper / `halt` failure**: Write error to stderr, emit `return 1 2>/dev/null || exit 1` to stdout, and exit `1`. Emitting `return 1 2>/dev/null || exit 1` is critical because `. <(...)` and `eval "$(...)"` reflect the exit status of the evaluated statements, not necessarily the child process status inside process substitution.
- **Normal mode (no hooks, no debug)**: Emit only `. '<single-quoted-target>'` lines. Zero variables or functions are created in the calling shell.
- **Hooks (`SHIMMER_PROFILE_PRE_COMMAND` / `SHIMMER_PROFILE_POST_COMMAND`)**: Emit `_shimmer_pre_hook_path="${PATH}"`, optional pre-hook subshell with `SHIMMER_HOOK_SCRIPT`, `SHIMMER_HOOK_TARGET`, and `SHIMMER_PRE_PATH`, `. '<target>'`, optional post-hook subshell adding `SHIMMER_HOOK_STATUS`, and `unset _shimmer_pre_hook_path` (plus `unset _shimmer_status` when post-hook is set).
- **Debug mode (`SHIMMER_DEBUG_MODE=timed` or `paused`)**: `shimmer profile-load` measures the `cksum` verification phase itself and emits:
  - Compact helper/variable setup using `_shimmer_*` names (timing via `date +%s%N` when supported else `date +%s`, diff formatting via `awk`).
  - For `paused`, a `printf 'continue paused? [Y] ' >&2` prompt reading from `/dev/tty` when `test -r /dev/tty && test -t 1`, otherwise reading directly from `fd 0` (no `fd 3` juggling needed because output is flat statements). On cancel, unset all emitted `_shimmer_*` vars/functions before returning `1`.
  - Per-script timing around `. '<target>'` and final `[<cksum> cksum] [<load> load] [<total> total]` summary line.
  - Explicit `unset` / `unset -f` teardown of only the `_shimmer_*` identifiers emitted by debug mode.

Unrecognized `SHIMMER_DEBUG_MODE` values are ignored silently.

### 7. Single-asset distribution and self-host cleanup

Delete `profile.d/load-manifest.sh`, remove the `load-manifest.sh` -> `shimmer--load-manifest.sh` special case in `lib/link.sh` and the exclusion in `lib/manifest.sh`, remove `profile.d/load-manifest.sh` from `.github/workflows/release.yml`, `SHA256SUMS`, `dockerfile.sandbox`, and `.mise.toml` lint/fmt file lists, and remove all three `# SYNC CONTRACT` comments.

Note: `profile.d/load-manifest.sh` is an existing symlink target (`shimmer--load-manifest.sh`) on self-hosted installs. Because `link__is_owned` recognizes links pointing into a configured shimmer source root or matching a verified prior manifest, `shimmer apply` automatically prunes stale `shimmer--load-manifest.sh` symlinks once upgraded.

## Risks / Trade-offs

- **[Process substitution portability]** `. <(/path/to/shimmer profile-load)` does not work in `dash`, `mksh`, `yash`, POSIX `/bin/sh`, or macOS Bash 3.2 (where `source /dev/fd/N` silently drops input). -> Mitigation: The emitted stream is pure POSIX `sh`; document `eval "$(/path/to/shimmer profile-load)"` alongside `. <(...)` and test both paths across the Bats and Docker multi-shell matrix.
- **[Breaking upgrade for existing shell rc files]** Existing rc files sourcing `~/.local/profile.d/shimmer--load-manifest.sh` will break after `shimmer apply` removes the symlink or on fresh `v2` installs. -> Mitigation: Bump contract version to `v2.<YYYYMM>.0` via `feat!:` Conventional Commit, document migration clearly in `README.md`, `docs/index.html`, and `CHANGELOG.md`.
- **[Legacy sidecar manifests rejected]** Pre-v1 installs with `manifest.cksum` pairs fail startup integrity check until regenerated. -> Mitigation: Emit a clear stderr message pointing users to run `shimmer cksum` (or `shimmer apply`).
- **[Retired `auto-update` silently stops updating]** Users accustomed to `auto-update` might wonder why mismatches persist. -> Mitigation: Emit a stderr warning on every invocation where `SHIMMER_INTEGRITY_MODE=auto-update` is set and degrade safely to `warn` without breaking login.
- **[Unquoted filter globs expanded by caller shell]** Running `shimmer profile-load *alias*` in a directory containing files expands `*alias*` before shimmer sees it. -> Mitigation: Document quoting (`'*alias*'`) in help text and docs; shimmer itself preserves whatever arguments arrive without further globbing.
- **[`eval` error status vs `. <(...)`]** If a user forgets `eval` or consumes stdout differently, `return 1 2>/dev/null || exit 1` handles both sourced and executed contexts cleanly, while `shimmer profile-load` also exits non-zero directly.

## Migration Plan

1. Implement `lib/profile_load.sh`, shared `manifest__verify_snapshot`, CLI/main/link/tooling/docs/test updates, and rebuild `bin/shimmer`.
2. Merge via a `feat!:` PR title so `scripts/next-version.sh` computes `v2.<YYYYMM>.0` and `.github/workflows/release.yml` opens the Release PR.
3. Verify the Release PR and gated `mise run ci:all` pass; release publishes `bin/shimmer` and `SHA256SUMS` only.
4. User upgrade path:
   - Replace `bin/shimmer` (or pull and run `shimmer apply` for self-hosted installs, which prunes stale `shimmer--load-manifest.sh`).
   - Run `shimmer cksum` once if migrating from a pre-v1 sidecar manifest.
   - Update shell rc to `. <(/path/to/shimmer profile-load)` (Bash 4+/Zsh/ksh93) or `eval "$(/path/to/shimmer profile-load)"` (POSIX `sh`/`dash`/`mksh`/`yash`/macOS Bash 3.2).
   - Remove `SHIMMER_INTEGRITY_MODE=auto-update` from shell env if set.
5. Rollback: Pin the prior `v1.x` GitHub Release (which still includes `bin/shimmer` and `profile.d/load-manifest.sh`).
