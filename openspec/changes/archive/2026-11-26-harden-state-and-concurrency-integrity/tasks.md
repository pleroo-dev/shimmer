# Tasks

## 1. Process Locking Atomicity & Scope

- [x] 1.1 Refactor `lock__path`, `lock__acquire`, and `lock__release` in `lib/lock.sh` to use atomic `mkdir` directory locking (`shimmer-<cksum>.lock.d`) with a PID file, and verify with `bats test/unit/lib/lock.bats`.
- [x] 1.2 Reorder execution in `scripts/build.sh` so `lock__acquire` executes before `dir add`, `dir rm`, and `refactor` mutations, and verify with `bats test/integration/03_locking.bats`.

## 2. Symlink Collision & Pruning Lifecycle

- [x] 2.1 Update `link__apply` in `lib/link.sh` to remove any pre-existing bare symlink in `${_tgt_subdir}/${_b}` when colliding across packages, and verify with tests in `test/integration/02_collisions.bats`.
- [x] 2.2 Update `link__apply` in `lib/link.sh` to actively prune any managed symlink whose target resolves into any configured source directory but is no longer in candidate packages, and verify with tests in `test/integration/sources.bats`.

## 3. Configuration Format & Path Normalization

- [x] 3.1 Update `source__add` in `lib/source.sh` to wrap legacy flat `sources.list` files under `[sources]` before appending new entries, and verify with tests in `test/unit/lib/source.bats`.
- [x] 3.2 Update `source__remove` in `lib/source.sh` to expand `~` and `~/` tokens when matching stored paths against targets in `awk`, and verify with tests in `test/unit/lib/source.bats`.

## 4. Runtime Integrity & Session Loader Resilience

- [x] 4.1 Update `profile.d/load-manifest.sh` sourcing detection to inspect `${0##*/}` when `BASH_VERSION` and `ZSH_VERSION` are unset, and verify direct sourcing in POSIX `sh` via `test/integration/04_manifest_loader.bats`.
- [x] 4.2 Update `profile.d/load-manifest.sh` to verify write permissions on `manifest.cksum` prior to modifying `manifest.tsv` during `auto-update`, and verify with `test/integration/04_manifest_loader.bats`.

## 5. Build and Full Integration Verification

- [x] 5.1 Rebuild standalone binary via `scripts/build.sh`, format via `shfmt`, and verify the complete test suite passes via `bats -r test`.
