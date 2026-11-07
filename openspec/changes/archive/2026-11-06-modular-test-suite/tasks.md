# Tasks: Modular Test Suite Architecture

## 1. Shared Helper Scaffolding

- [x] 1.1 Create `test/test_helper.bash` defining `common_setup` and
  `common_teardown` routines with canonical path handling and sandbox setup.
- [x] 1.2 Run `shellcheck -s sh test/test_helper.bash` to verify POSIX
  compliance.

## 2. Modular Test Suite Migration

- [x] 2.1 Create `test/01_defaults.bats` covering target directory defaults and
  overrides.
- [x] 2.2 Create `test/02_discovery.bats` covering package discovery ignoring
  hidden and underscore directories.
- [x] 2.3 Create `test/03_categories.bats` covering category traversal defaults,
  environment overrides, and positional arguments.
- [x] 2.4 Create `test/04_namespacing.bats` covering `profile.d` prefixing and
  unique binary linking.
- [x] 2.5 Create `test/05_collisions.bats` covering binary collision fallback
  and post-loop warnings.
- [x] 2.6 Create `test/06_self_hosting.bats` covering `bin/../..` path resolution
  and self-linking.
- [x] 2.7 Create `test/07_external.bats` covering external regular file and
  symlink coexistence.
- [x] 2.8 Create `test/08_options.bats` covering strict POSIX option precedence.
- [x] 2.9 Create `test/09_modes.bats` covering `--mode=remove` pruning and
  external preservation.
- [x] 2.10 Create `test/10_locking.bats` covering process locking and stale lock
  reclamation.
- [x] 2.11 Remove the monolithic `test/shimmer.bats` file.

## 3. End-to-End Quality Verification

- [x] 3.1 Execute individual test domain files with `bats` to verify independent
  execution.
- [x] 3.2 Run `mise run test` to verify all 16 tests pass across the modular test
  files.
- [x] 3.3 Run `mise run ci` to verify full CI compliance (lint, format, test,
  markdown, strict spec validation).
