# Proposal

## Why

Recent audits identified several critical state desynchronization, race condition, and parser edge cases across `shimmer`:
1. When a binary collision arises after a package was already linked, the preexisting bare symlink is never removed, causing callers to run conflicting binaries without namespacing.
2. Symlinks pointing to valid source files are never pruned when a source is removed or modified, leaving ghost symlinks permanently in target directories.
3. Mutations in `dir add`, `dir rm`, and `refactor` happen before process locking, and the file-based lock has a time-of-check to time-of-use (TOCTOU) deletion race on stale locks.
4. `source__add` corrupts flat `sources.list` files, `source__remove` fails on tilde (`~/`) paths, and `load-manifest.sh` fails to source profile scripts in standard POSIX shells like `/bin/sh` and `dash`.

Hardening these behaviors now ensures that package linking, process concurrency, configuration persistence, and session startup are rock-solid and fail-safe.

## What Changes

- **Early Process Locking**: Acquire the process lock at the entry of `main()` before executing `dir add`, `dir rm`, `refactor`, or `apply`.
- **Atomic Directory Locking**: Transition from file linking to atomic `mkdir` directory locks with internal PID tracking, preventing TOCTOU races during stale lock recovery.
- **Collision Cleanup**: Actively unlink preexisting bare destination links when a duplicate binary name collision is detected.
- **Active Orphaned Symlink Pruning**: Prune any symlink in destination directories whose target points into any configured source directory but is no longer an active candidate.
- **Safe `sources.list` Migration**: Wrap legacy flat `sources.list` files into a declarative `[sources]` section when adding entries, preventing parser breakage.
- **Tilde Path Removal**: Expand leading `~/` and `~` in `source__remove` when matching targets against `sources.list`.
- **POSIX Shell Sourcing Detection**: Update `load-manifest.sh` so POSIX `sh`, `dash`, and `ash` detect sourcing accurately via `$0` inspection rather than falling back to eval mode.
- **Sidecar Checksum Write Gating**: Verify that `manifest.cksum` is writable before rewriting `manifest.tsv` during `auto-update`.

## Capabilities

### New Capabilities
None.

### Modified Capabilities
- `symlink-distribution`: Update process locking to cover all mutation commands, switch to atomic directory locking, enforce bare link unlinking on collisions, and actively prune unconfigured source links.
- `source-management`: Auto-upgrade legacy flat sources files to `[sources]` on add, and normalize tilde expansion during removal.
- `runtime-integrity`: Support reliable sourcing detection under POSIX `sh`/`dash`/`ash`, and verify write permissions for `manifest.cksum` prior to `manifest.tsv` auto-update.

## Impact

- Affected files: `lib/lock.sh`, `lib/link.sh`, `lib/source.sh`, `scripts/build.sh`, `profile.d/load-manifest.sh`, and bundled `bin/shimmer`.
- Test suites: New and updated unit and integration tests in `test/unit/` and `test/integration/`.
- Backward compatibility: Preserved; CLI syntax and existing `sources.list` files remain compatible.
