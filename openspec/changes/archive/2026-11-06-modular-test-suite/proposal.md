# Proposal: Modular Test Suite Architecture

## Why

The test suite currently resides in a single monolithic file
(`test/shimmer.bats`) containing 16 test cases. As multiple contributors and
feature branches add tests concurrently, this structure creates recurring merge
conflicts and makes it difficult to test specific features in isolation.
Refactoring `test/` into focused, domain-specific `.bats` files sharing a common
`test/test_helper.bash` eliminates merge conflicts, improves test modularity,
and preserves full execution compatibility.

## What Changes

- Introduce `test/test_helper.bash` encapsulating shared sandbox creation,
  canonical path resolution, package scaffolding, and teardown logic.
- Modularize test cases into focused `.bats` files:
  - `test/01_defaults.bats`: Default target and environment overrides.
  - `test/02_discovery.bats`: Hidden and underscore directory filtering.
  - `test/03_categories.bats`: Category selection and precedence.
  - `test/04_namespacing.bats`: `profile.d` prefixing and binary naming.
  - `test/05_collisions.bats`: Binary collision fallback and warnings.
  - `test/06_self_hosting.bats`: `bin/../..` path resolution and self-linking.
  - `test/07_external.bats`: External regular file and symlink coexistence.
  - `test/08_options.bats`: Strict POSIX option precedence.
  - `test/09_modes.bats`: Apply and remove mode execution.
  - `test/10_locking.bats`: Concurrency control and stale lock reclamation.
- Remove the monolithic `test/shimmer.bats` file.
- Verify seamless compatibility with `mise run test` and `mise run ci`.

## Capabilities

### New Capabilities

No new capabilities are introduced in this change.

### Modified Capabilities

- `developer-tooling`: Updates testing requirements to mandate modular domain
  test files and shared helper scaffolding.

## Impact

- Refactors the `test/` directory layout.
- No impact on `shimmer/bin/shimmer` production implementation or behavior.
