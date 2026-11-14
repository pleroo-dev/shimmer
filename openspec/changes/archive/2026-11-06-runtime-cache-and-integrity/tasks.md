# Tasks: Runtime Cache, Integrity Checks, and Debug Telemetry

## 1. Manifest Compilation & Snapshot Mode

- [x] 1.1 Implement `--mode=snapshot` and manifest compilation in
  `shimmer/bin/shimmer`, generating `${TARGET_DIR}/shimmer/config.rc` with
  canonical targets and checksums.
- [x] 1.2 Update `--mode=apply` to compile `${TARGET_DIR}/shimmer/config.rc`
  upon successful link creation.
- [x] 1.3 Create `test/11_manifest.bats` verifying that `apply` and `snapshot`
  generate `config.rc` with valid `profile.d` and `bin` records.
- [x] 1.4 Update `compile_manifest` in `shimmer/bin/shimmer` to generate
  `${TARGET_DIR}/shimmer/config.rc.hash` and add Step 0 self-integrity check.
- [x] 1.5 Implement `--help` and `-h` in `shimmer/bin/shimmer` displaying
  comprehensive documentation and exiting 0.

## 2. Integrity Modes Enforcement (config.rc)

- [x] 2.1 Implement `warn` mode in `config.rc` sourcing scripts and emitting a
  post-loading warning summary on checksum mismatch.
- [x] 2.2 Implement `halt` mode in `config.rc` aborting execution immediately on
  any checksum mismatch.
- [x] 2.3 Implement `skip` mode in `config.rc` skipping modified `profile.d`
  scripts while loading verified ones and reporting skips post-load.
- [x] 2.4 Implement `auto-update` mode in `config.rc` rewriting the manifest hash
  and reporting updates post-load.
- [x] 2.5 Create `test/12_integrity_modes.bats` verifying all 4 integrity modes.
- [x] 2.6 Add Bats test in `test/12_integrity_modes.bats` verifying that
  tampering with `config.rc` triggers Step 0 self-integrity halt.

## 3. Anti-Laundering Execution Gating

- [x] 3.1 Implement TTY and `SHIMMER_CI` gating in `config.rc`, degrading
  `auto-update` to `warn` in non-interactive sessions.
- [x] 3.2 Create `test/13_anti_laundering.bats` verifying that non-interactive
  subshells degrade `auto-update` and that `SHIMMER_CI=1` permits updates.

## 4. Startup Debug Profiling & Step Debugging

- [x] 4.1 Implement `SHIMMER_DEBUG_MODE=time` telemetry in `config.rc` probing
  `date --help` for high-resolution timing and outputting single-line metrics.
- [x] 4.2 Implement `SHIMMER_DEBUG_MODE=stutter` in `config.rc` displaying
  telemetry and prompting `continue stutter? [Y]` on `stderr`.
- [x] 4.3 Create `test/14_debug_profiling.bats` verifying timing output and
  stutter continuation/cancellation.
- [x] 4.4 Add Bats test in `test/08_options.bats` asserting `shimmer --help` and
  `shimmer -h` output full help documentation and exit 0.

## 5. Documentation & End-to-End Verification

- [x] 5.1 Update `README.md` documenting session manifest sourcing, integrity
  modes, anti-laundering gates, and Homebrew coreutils recommendations.
- [x] 5.2 Run `mise run ci` to verify that all modular tests, linters, and
  strict OpenSpec validation pass.
