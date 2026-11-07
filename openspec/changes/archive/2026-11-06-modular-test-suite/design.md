# Design: Modular Test Suite Architecture

## Context

See `proposal.md` for background and motivation. The test suite currently
consists of a single monolithic file (`test/shimmer.bats`) containing 16 test
cases. As multiple developers and AI agents modify tests simultaneously, this
creates unnecessary merge conflicts.

## Goals / Non-Goals

**Goals:**

- Centralize test environment fixtures in `test/test_helper.bash`.
- Divide tests into numbered, domain-focused `.bats` files.
- Enable independent execution of individual test domains without running the
  entire suite.
- Maintain seamless integration with `mise run test` and `mise run ci`.

**Non-Goals:**

- Changing any test assertion logic or modifying production code.
- Adding third-party testing frameworks beyond Bats.

## Decisions

### Decision 1: Shared Helper Fixture (test/test_helper.bash)

Common setup and teardown routines are extracted to `test/test_helper.bash`:

```bash
common_setup() {
  TEST_DIR="$(mktemp -d)"
  TEST_DIR="$(realpath "${TEST_DIR}")"
  export HOME="${TEST_DIR}/home"
  mkdir -p "${HOME}"
  ...
}

common_teardown() {
  rm -rf "${TEST_DIR}"
}
```

Each individual test file sources the helper via `load test_helper` and invokes
`common_setup` / `common_teardown`.

### Decision 2: Domain-Focused Numbered Test Files

Tests are split into 10 cohesive files:

- `01_defaults.bats`: Default target directory and environment overrides.
- `02_discovery.bats`: Ignoring hidden (`.*`) and underscore (`_*`) dirs.
- `03_categories.bats`: Category resolution and parameter precedence.
- `04_namespacing.bats`: `profile.d` prefixing and unique binary linking.
- `05_collisions.bats`: Binary collision fallback and warning output.
- `06_self_hosting.bats`: Self-hosting `bin/../..` path resolution.
- `07_external.bats`: External regular file and symlink coexistence.
- `08_options.bats`: Strict POSIX option precedence before operands.
- `09_modes.bats`: `--mode=remove` execution and external preservation.
- `10_locking.bats`: Process locking and stale lock reclamation.

Numbered prefixes preserve a logical execution progression while ensuring
isolated diffs for future PRs.

### Decision 3: Zero Mise Configuration Changes

Because Bats natively accepts a directory argument (`bats test/`) and runs all
contained `.bats` files in alphabetical order, `.mise.toml`'s existing
`run = "bats ${PWD}/test"` task remains 100% compatible without modifications.

## Risks / Trade-offs

- **Path resolution of test helper:** Bats `load` resolves relative to the
  current test file directory.
  → *Mitigation:* Placing `test_helper.bash` directly in `test/` alongside
  `*.bats` allows straightforward `load test_helper`.
