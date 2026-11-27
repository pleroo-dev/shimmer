# Design

## Context

See `proposal.md` for background. Following the ponytail audit, `refactor` overlay creation and the shell startup loader have specific areas for hardening:
1. `refactor__parse_items` used `IFS=',' set -- ${_payload}` unquoted, splitting file paths that contain spaces.
2. `refactor__create_overlay` did not clean overlay category directories (`bin/`, `profile.d/`), leaving old symlinks around when an overlay is updated with different files.
3. `load-manifest.sh` runs `stat -c '%Y:%s' / >/dev/null 2>&1` on every shell startup to detect BSD vs GNU `stat`, adding an external process fork to every new shell.

## Goals / Non-Goals

**Goals:**
- Parse comma-separated `--bin` and `--profile` arguments without unquoted word-splitting, preserving spaces in target paths.
- Ensure `rm -rf "${_overlay_dir}/bin" && mkdir -p "${_overlay_dir}/bin"` (and same for `profile.d`) runs before writing new symlinks into an overlay.
- Optimize `stat` flag detection in `load-manifest.sh` to avoid redundant external process forks on shell startup.

**Non-Goals:**
- Rewriting `refactor` option parsing or changing `--as` syntax.
- Changing `manifest.tsv` signature semantics.

## Decisions

### Decision 1: Pure POSIX Loop for Token Splitting in `refactor__parse_items`
- **Choice**: Loop through the comma-delimited payload using standard POSIX parameter expansion:

  ```sh
  _cur="${_payload}"
  while test -n "${_cur}"; do
    case "${_cur}" in
      *,*)
        _token="${_cur%%,*}"
        _cur="${_cur#*,}"
        ;;
      *)
        _token="${_cur}"
        _cur=""
        ;;
    esac
    # process _token with spaces preserved
  done
  ```

- **Rationale**: Completely avoids `IFS=',' set -- ${_payload}`, which performs word-splitting on spaces in POSIX `sh`. Pure shell logic with zero subprocess forks.
- **Alternatives Considered**:
  - `awk`: Requires a subprocess fork.
  - Setting `IFS=','` with `set -f` (noglob): While noglob stops glob expansion, word splitting on `$IFS` still splits `$*` unless carefully handled; parameter expansion loop is clearer and immune to IFS side effects.

### Decision 2: Atomic Category Overlay Re-creation
- **Choice**: For categories being populated in `refactor__create_overlay`, clean and recreate the destination category directory:

  ```sh
  if test -n "${_bin_items}"; then
    _bin_dir="${_overlay_dir}/bin"
    rm -rf "${_bin_dir}" && mkdir -p "${_bin_dir}"
    ...
  fi
  ```

  And similarly for `profile.d`.
- **Rationale**: User explicitly directed `rm -rf "${_overlay_dir}/bin" && mkdir -p "${_overlay_dir}/bin"`. Ensures stale symlinks are eliminated immediately when an overlay is refreshed.

### Decision 3: Efficient Stat Flag Detection in `load-manifest.sh`
- **Choice**: Check OS type / kernel name via `uname -s` or environment variable cache (`SHIMMER_STAT_FLAG`).

  ```sh
  if test -z "${_shimmer_stat_flag:-}"; then
    case "$(uname -s 2>/dev/null)" in
      Darwin | *BSD*)
        _shimmer_stat_flag="-f"
        _shimmer_stat_fmt='%m:%z'
        ;;
      *)
        _shimmer_stat_flag="-c"
        _shimmer_stat_fmt='%Y:%s'
        ;;
    esac
  fi
  ```

- **Rationale**: `uname -s` is deterministic across Darwin/BSD (which use `-f '%m:%z'`) vs Linux/GNU (which use `-c '%Y:%s'`), avoiding the need to execute `stat /` with error-discard probing on every shell startup.

## Risks / Trade-offs

- **[Risk]** Non-GNU Linux using a BSD stat or non-standard BSD system.
  → **Mitigation**: Standard Linux distributions (GNU coreutils / busybox / musl) support `-c '%Y:%s'`, and macOS/FreeBSD/OpenBSD use `-f '%m:%z'`. Users with custom setups can still override via environment if necessary.
