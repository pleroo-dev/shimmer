# Tasks

## 1. Refactor Argument Whitespace & Overlay Cleanliness

- [x] 1.1 In `lib/refactor.sh`, update `refactor__parse_items` to split comma-delimited tokens using a POSIX parameter expansion loop instead of unquoted `IFS=',' set -- ${_payload}`, preserving paths containing whitespace, verifying with `bats test/unit/lib/refactor.bats`.
- [x] 1.2 In `lib/refactor.sh`, update `refactor__create_overlay` to execute `rm -rf "${_bin_dir}" && mkdir -p "${_bin_dir}"` and `rm -rf "${_profile_dir}" && mkdir -p "${_profile_dir}"` before populating links, ensuring removed/stale symlinks are pruned, verifying with `bats test/unit/lib/refactor.bats`.
- [x] 1.3 Add integration tests in `test/integration/05_refactor.bats` (or `test/unit/lib/refactor.bats`) verifying refactor with paths containing spaces and verification that updating an overlay removes stale symlinks.

## 2. Loader Subprocess Optimization

- [x] 2.1 In `profile.d/load-manifest.sh` (and `lib/manifest.sh` if appropriate), optimize BSD/GNU stat format detection to avoid running external `stat` probe commands on every interactive shell session startup, verifying with `test/integration/04_manifest_loader.bats`.

## 3. Build & Test Suite Verification

- [x] 3.1 Rebuild standalone binary via `scripts/build.sh`, run `shfmt`, and verify the complete test suite passes via `bats -r test`.
