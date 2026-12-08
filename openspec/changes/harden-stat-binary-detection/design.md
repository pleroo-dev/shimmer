# Design

## Context

See `proposal.md` for motivation. Previously (`2026-11-26-refactor-robustness-and-loader-perf`), `lib/manifest.sh` and `profile.d/load-manifest.sh` switched from `stat -c '%Y:%s' /` startup probing to `uname -s` kernel inspection to save a subprocess fork. However:
1. `$(uname -s)` itself incurs one subprocess fork, yielding zero net fork reduction over probing `stat` on the first target file.
2. Kernel name (`Darwin`) does not determine userland `stat` semantics when `profile.d` scripts prepend GNU `coreutils` (`/opt/homebrew/gnubin`) to `PATH`. Passing BSD `-f '%m:%z'` to GNU `stat` invokes `--file-system`, producing 6 lines of human-readable filesystem diagnostics that corrupt `manifest.tsv` and break `> --max-cksum` binary checks.
3. Both `lib/manifest.sh` and `profile.d/load-manifest.sh` must remain strict POSIX `sh` (`require-variable-braces`, no `local`, no arrays) and `load-manifest.sh` must unset all `_shimmer_*` functions and variables on every exit path.

## Goals / Non-Goals

**Goals:**
- Resolve `<mtime>:<size>` accurately across GNU/BusyBox `stat` (`-c '%Y:%s'`) and BSD/macOS `stat` (`-f '%m:%z'`) regardless of `uname -s` or `PATH` ordering differences between interactive `shimmer cksum` and early `load-manifest.sh` startup.
- Keep subprocess fork count less than or equal to the current `uname -s` baseline (zero extra probe forks when `-c` succeeds on the first file; at most one fallback fork on the first file under BSD `stat`).
- Strictly guarantee single-line numeric `<mtime>` and `<size>` tokens via pure POSIX `case` pattern validation.

**Non-Goals:**
- Changing the `manifest.tsv` schema (`#type\treal_path\tspec_data\tlink_path`) or `mtime:size:[checksum]` signature format.
- Altering user `PATH` ordering inside `shimmer` or `load-manifest.sh`.

## Decisions

### Decision 1: Lazy In-Shell First-File Probing Without Command-Substitution Subshells

- **Choice**: Implement `_manifest__stat_meta <file>` in `lib/manifest.sh` (populating `_MANIFEST__META`) and `_shimmer_stat_meta <file>` in `profile.d/load-manifest.sh` (populating `_shimmer_meta`) called directly in the current shell rather than inside `$(...)`.
  1. If cached flags (`MANIFEST__STAT_FLAG` / `_shimmer_stat_flag` and format) are non-empty, run `stat "${flag}" "${fmt}" "${file}" 2>/dev/null` and validate the output.
  2. If uncached — or if cached flags fail validation (self-healing a stale `SHIMMER_STAT_FLAG` across `PATH` changes) — try `stat -c '%Y:%s' "${file}" 2>/dev/null`; if valid, cache `-c` / `'%Y:%s'` and store the result.
  3. Otherwise try `stat -f '%m:%z' "${file}" 2>/dev/null`; if valid, cache `-f` / `'%m:%z'` and store the result.
  4. Otherwise store `""` and return `1`.
- **Rationale**:
  - Calling the helper directly (not inside `$(_manifest__stat_meta ...)`) preserves updated `MANIFEST__STAT_FLAG` / `_shimmer_stat_flag` state in the parent shell across loop iterations and eliminates 1 subshell fork per file.
  - Trying `-c '%Y:%s'` first succeeds in 1 `stat` call on Linux and on macOS with `gnubin` (0 probe overhead, 1 fewer fork than `uname -s`), while BSD `/usr/bin/stat` immediately rejects `-c` (`illegal option -- c`) and succeeds on `-f '%m:%z'` (matching the prior `uname -s` + `N` fork count across `N` files).
- **Alternatives Considered**:
  - *Hardcoding `/usr/bin/stat` on Darwin*: Fails on NixOS/non-standard prefixes and prevents unit-testing `stat` implementations via `PATH` shims on Linux CI.
  - *Up-front `stat -c '%Y:%s' /` before the loop*: Adds an unconditional extra `stat /` fork even when `manifest.tsv` is missing or empty, whereas lazy first-file probing reuses the first file's actual metadata result.

### Decision 2: Pure POSIX `case` Validation for `^[0-9]+:[0-9]+$`

- **Choice**: Validate candidate `stat` output `_out` with nested POSIX `case` statements:

  ```sh
  case "${_out}" in
    [0-9]*:[0-9]*)
      case "${_out}" in
        *:*:* | *[!0-9:]*) ;;
        *) # valid single-line <digits>:<digits> ;;
      esac
      ;;
  esac
  ```

- **Rationale**: Rejects empty strings, missing halves (`123:`, `:456`), extra colons (`1:2:3`), and any non-digit/non-colon character (including newlines, spaces, quotes, and letters from GNU `stat -f` `--file-system` output) in pure shell arithmetic/pattern matching with zero `grep`/`awk`/`expr` forks.

## Risks / Trade-offs

- **[Risk]** New internal helper/variables in `profile.d/load-manifest.sh` leaking into the user's interactive shell on normal completion or early `halt`/`paused` return.
  → **Mitigation**: Prefix all new identifiers with `_shimmer_` (`_shimmer_stat_meta`, `_shimmer_sm_file`, `_shimmer_sm_out`) and `unset` / `unset -f` them in both the early-exit teardown blocks and final session teardown, verified by existing `eval_stream.bats` and `04_manifest_loader.bats` leak checks.
