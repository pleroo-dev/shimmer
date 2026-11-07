# Tasks: Initial Spec for Shimmer

## 1. Tooling & Environment Setup

- [x] 1.1 Create `.mise.toml` configuring `bats-core`, `shellcheck`, `shfmt`,
  and `markdownlint-cli2`, with defined tasks for linting, formatting, and
  testing.
- [x] 1.2 Verify mise environment activation and ensure all four CLI tools are
  executable.
- [x] 1.3 Update `.mise.toml` task definitions to target `shimmer/bin/shimmer`.

## 2. Test Suite Scaffolding (Bats)

- [x] 2.1 Migrate test suite to `test/shimmer.bats` with setup/teardown fixtures
  generating isolated packages and target sandboxes.
- [x] 2.2 Add Bats tests verifying target directory defaults (`${HOME}/.local`)
  and environment overrides (`SHIMMER_TARGET` / `TARGET_DIR` / `LOCAL_PREFIX`).
- [x] 2.3 Add Bats tests verifying category resolution precedence: positional
  parameters take precedence over `SHIMMER_CATEGORIES` and `SHIMMER_SUBDIRS`,
  falling back to `bin profile.d`.
- [x] 2.4 Add Bats tests verifying that `profile.d` files are always created with
  `${pkg}--${basename}` relative symlinks.
- [x] 2.5 Add Bats tests verifying `bin` unique linking (`${basename}`),
  collision fallback (`${pkg}--${basename}`), and warnings on `stderr`.
- [x] 2.6 Add Bats tests verifying self-hosting path resolution and self-linking
  when invoked from `shimmer/bin/shimmer`.
- [x] 2.7 Add Bats tests for external destination collisions (regular file and
  external symlink), verifying preservation and fallback warning.
- [x] 2.8 Add Bats tests verifying strict POSIX option precedence before
  positional category operands.
- [x] 2.9 Add Bats tests verifying `--mode=remove` prunes owned links and
  preserves external files or links.
- [x] 2.10 Add Bats tests verifying process locking and stale lock reclamation.

## 3. POSIX Shimmer Implementation

- [x] 3.1 Relocate implementation from `linker/bin/linker` to
  `shimmer/bin/shimmer`.
- [x] 3.2 Implement strict POSIX option parsing loop for `--mode`,
  `--source-dir`, `--target-dir`, and `--state-dir` preceding categories.
- [x] 3.3 Implement atomic process locking via `cksum` with signal traps and
  stale lock reclamation.
- [x] 3.4 Implement self-hosting `*/bin/shimmer` source directory resolution
  (`bin/../..`) and package discovery ignoring `.*` and `_*`.
- [x] 3.5 Implement combined category selection and apply mode linking with
  stream-based duplicate detection and external collision coexistence.
- [x] 3.6 Implement `--mode=remove` execution pruning only symlinks resolving
  into `SOURCE_DIR`.

## 4. Verification & Documentation

- [x] 4.1 Run `shellcheck -s sh shimmer/bin/shimmer` to verify zero POSIX lint
  warnings.
- [x] 4.2 Run `shfmt -ln posix -i 2 -ci -d shimmer/bin/shimmer` to verify POSIX
  formatting standards.
- [x] 4.3 Run `bats test/shimmer.bats` to verify all end-to-end integration and
  unit tests pass.
- [x] 4.4 Update `README.md` documenting `shimmer`, options, modes, category
  rules, and dev workflows.
- [x] 4.5 Run `markdownlint-cli2 "README.md" "openspec/**/*.md"` to verify
  documentation formatting.
