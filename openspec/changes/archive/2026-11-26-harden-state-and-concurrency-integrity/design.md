# Design

## Context

See `proposal.md` for background and motivation. `shimmer` operates in strict POSIX `sh` environments across macOS, Linux (Debian, Alpine, RHEL), and BSD. It relies on atomic operations, filesystem realpath resolution, and pure relative symlinking without external dependencies.

## Goals / Non-Goals

**Goals:**
- Eliminate race conditions and TOCTOU bugs in process locking during concurrent CLI invocations.
- Guarantee that collision namespacing is cleanly applied without leaving conflicting bare symlinks behind.
- Guarantee that removing a source or package subtree prunes orphaned symlinks from destination directories.
- Ensure that `sources.list` manipulations are robust against flat-format legacy files and tilde paths.
- Ensure that shell session startup via `load-manifest.sh` works seamlessly across all POSIX shells without integrity gate deadlock.

**Non-Goals:**
- Refactoring CLI option parsing flags or dead code cleanup (deferred to Phase 2).
- Introducing binary dependencies like `flock` or non-POSIX shell features.

## Decisions

### Decision 1: Atomic Directory Locking (`mkdir`)
- **Choice**: Replace file link locking with an atomic lock directory: `${_state_dir}/shimmer-${_cksum}.lock.d`. Write the current PID to `${_lock_dir}/pid`.
- **Rationale**: POSIX guarantees that `mkdir` is an atomic system call that fails with `EEXIST` if the path already exists. This completely avoids file creation and race conditions. Stale locks are checked by reading `${_lock_dir}/pid` and testing `kill -0`. If dead, the stale lock directory is removed and reacquired cleanly.
- **Alternatives Considered**:
  - `flock(1)`: Non-standard across macOS and minimal containers (Alpine/BusyBox).
  - Temporary file hard-linking (`ln`): Susceptible to stale cleanup deletion races.

### Decision 2: Universal Mutation Lock Scope
- **Choice**: In `scripts/build.sh`, move `lock__acquire` to the start of `main()`, ahead of `dir add`, `dir rm`, `refactor`, and `apply`.
- **Rationale**: Any subcommand modifying `sources.list`, refactor overlays, or destination symlinks must be serialized. Read-only commands (`list` and `dir list`) exit before lock acquisition.
- **Alternatives Considered**:
  - Multiple granular locks: Unnecessary complexity; operations are sub-second CLI runs.

### Decision 3: Explicit Bare Symlink Unlinking on Collision
- **Choice**: In `link__apply`, whenever a collision is detected (`_duplicates`), inspect `${_tgt_subdir}/${_b}`. If it is a symlink pointing to any candidate source file, explicitly remove it (`rm -f`) before creating namespaced links (`${pkg}--${_b}`).
- **Rationale**: Prevents stale un-namespaced commands from lingering when a new conflicting package is introduced after a prior single-package run.

### Decision 4: Active Orphaned Symlink Pruning
- **Choice**: In `link__apply`, prune any symlink in `${_tgt_subdir}` whose target resolves inside any configured source root (`${_s_root}/*`) but is not present in the current execution's candidate link set.
- **Rationale**: Symlink pruning must not rely solely on checking if the destination target has vanished from disk (`test ! -e`). When a source or package is removed from configuration, the file still exists on disk, but its symlink in `${_tgt_subdir}` is orphaned and must be removed.

### Decision 5: Seamless Legacy `sources.list` Upgrade
- **Choice**: In `source__add`, detect if `sources.list` is a flat list without section headers (`! grep -Eq '^[[:space:]]*\['`). If so, rewrite existing entries as `path=<dir>` beneath a `[sources]` section header before appending the new entry.
- **Rationale**: Prevents flat files from having raw `path=...` strings appended to them, which previously caused `source__read` to fail and ignore the newly added entry.

### Decision 6: Tilde Expansion in `source__remove`
- **Choice**: In the `awk` script of `source__remove`, normalize token paths starting with `~/` by replacing `~` with `ENVIRON["HOME"]` before comparing `p == target`.
- **Rationale**: Allows removing sources stored with `path=~/tools` regardless of whether the user passes `~/tools` or the canonical `/Users/.../tools`.

### Decision 7: Portable Sourcing Detection in `load-manifest.sh`
- **Choice**: When `ZSH_VERSION` and `BASH_VERSION` are unset, evaluate `${0##*/}`. If `${0##*/}` does not match `*load-manifest.sh` (e.g., it is `sh`, `dash`, `ash`, or `-sh`), treat the script as sourced (`_is_sourced=1`).
- **Rationale**: In standard POSIX shells like Dash on Ubuntu/Debian or Busybox Ash on Alpine, `$0` preserves the shell executable name when a file is sourced with `.`.

### Decision 8: Two-Way Write Permission Gate for Auto-Update
- **Choice**: In `load-manifest.sh`, test `test -w "${_shimmer_manifest_cksum_file}"` in addition to `manifest.tsv`. If either is not writable, degrade `auto-update` to `warn`.
- **Rationale**: Prevents updating `manifest.tsv` without updating `manifest.cksum`, which otherwise halts all future terminal startups with a critical tamper error.

## Risks / Trade-offs

- **[Risk]** Stale directory locks left behind after `SIGKILL` (-9).
  → **Mitigation**: Stale check inspects PID in `${_lock_dir}/pid` and uses `kill -0` to detect dead processes, logging a warning and reclaiming the lock directory.
- **[Risk]** Heavy directory traversal during orphan pruning.
  → **Mitigation**: Candidate links are collected in memory during category iteration; orphan check is bounded to the immediate entries of `${_tgt_subdir}` (e.g. `~/.local/bin/*`).
