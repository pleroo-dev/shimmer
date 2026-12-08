# Tasks

## 1. Portable Stat Metadata Extraction in `lib/manifest.sh`

- [x] 1.1 Replace `uname -s` stat flag initialization in `lib/manifest.sh` with lazy in-shell `_manifest__stat_meta` probing (`-c '%Y:%s'` vs. `-f '%m:%z'`), strict single-line `<digits>:<digits>` POSIX `case` validation, stale `SHIMMER_STAT_FLAG` self-healing, and safe empty fallback in `manifest__compute_sig`, and verify `shellcheck -s sh lib/manifest.sh` passes.
- [x] 1.2 Add unit tests in `test/unit/lib/manifest.bats` covering GNU `stat` under simulated `Darwin` `uname`, BSD-only `stat` shim fallback, stale `SHIMMER_STAT_FLAG` self-healing, and malformed/multi-line `stat` graceful degradation, and verify `bats test/unit/lib/manifest.bats` passes.

## 2. Portable Stat Metadata Verification in `profile.d/load-manifest.sh`

- [x] 2.1 Replace `uname -s` stat flag initialization in `profile.d/load-manifest.sh` with `_shimmer_stat_meta` lazy probing and `<digits>:<digits>` validation, update all early-exit and final teardown `unset` / `unset -f` lists to clean up `_shimmer_stat_meta` and its scratch variables, and verify `shellcheck -s sh profile.d/load-manifest.sh` passes.

## 3. Bundled Build and End-to-End Integration Verification

- [x] 3.1 Rebuild `bin/shimmer` via `mise run build` and add end-to-end integration tests in `test/integration/04_manifest_loader.bats` simulating a `profile.d` script that prepends a GNU `stat` `gnubin` directory on `Darwin` (covering `shimmer cksum` followed immediately by fresh BSD-`stat` startup and inherited-`gnubin` subshell startup with `> --max-cksum` binary entries), verifying `bats test/integration/04_manifest_loader.bats test/integration/eval_stream.bats` passes.
- [x] 3.2 Run full CI verification (`mise run ci` and `openspec validate harden-stat-binary-detection --strict`) and confirm `shfmt`, `shellcheck`, `markdownlint-cli2`, all Bats suites, and OpenSpec validation pass with zero warnings or errors.
