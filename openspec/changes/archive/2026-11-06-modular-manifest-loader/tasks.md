# Tasks: Modular Manifest Loader and XDG State Relocation

## 1. Static Loader Implementation

- [x] 1.1 Create `shimmer/profile.d/load-manifest.sh` implementing step-zero
  data integrity checks on `manifest.hash`, 4 integrity modes, anti-laundering
  gates, and debug profiling (`time`, `stutter`).
- [x] 1.2 Implement direct TSV rewriting and hash updates in `load-manifest.sh`
  when running under `auto-update` mode.

## 2. Decoupled Manifest Generation

- [x] 2.1 Refactor `compile_manifest` in `shimmer/bin/shimmer` to write pure TSV
  records and `manifest.hash` into `${STATE_DIR}/shimmer/manifest.tsv`,
  stripping embedded shell script templating.
- [x] 2.2 Update category scanning in `shimmer/bin/shimmer` to exclude
  `load-manifest.sh` from `manifest.tsv`.

## 3. Test Suite Alignment

- [x] 3.1 Update `test/11_manifest.bats` verifying that `manifest.tsv` and
  `manifest.hash` are created in `${STATE_DIR}/shimmer` and that
  `shimmer--load-manifest.sh` is linked into `${TARGET_DIR}/profile.d/`.
- [x] 3.2 Update `test/12_integrity_modes.bats`, `test/13_anti_laundering.bats`,
  and `test/14_debug_profiling.bats` to source `load-manifest.sh`.

## 4. Documentation & CI Verification

- [x] 4.1 Update `README.md` and `show_help` in `shimmer/bin/shimmer` documenting
  `load-manifest.sh` sourcing and XDG state path locations.
- [x] 4.2 Run `mise run ci` to verify that all modular tests, linters, and
  strict OpenSpec validation pass.
