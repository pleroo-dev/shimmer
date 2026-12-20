# Tasks

## 1. Shared Manifest Verification and Sync-Contract Cleanup

- [x] 1.1 Extract `manifest__verify_snapshot` in `lib/manifest.sh` to validate `#shimmer-manifest-v1\t<cksum>`, line 2 header columns, and line 3 `#target\t` binding into a caller-managed snapshot file, and refactor `manifest__ownership` to reuse it (removing `# SYNC CONTRACT` comments from `lib/manifest.sh` and `lib/lock.sh`). Verify with `bats test/unit/lib/manifest.bats test/unit/lib/lock.bats`.
- [x] 1.2 Remove the `load-manifest.sh` exclusion rule from `manifest__compile` in `lib/manifest.sh`, update `test/unit/lib/manifest.bats` to drop standalone loader assertions and cover `manifest__verify_snapshot` (valid v1, tampered payload, legacy sidecar rejection), and verify with `bats test/unit/lib/manifest.bats`.

## 2. CLI Mode Parsing and Lock-Free Dispatch

- [x] 2.1 Update `lib/opts.sh` to recognize `profile-load` as both a leading verb and `--mode=profile-load`, skip bare-directory-path rejection in `profile-load` mode, preserve filter operands verbatim in `CMD__PROFILE_FILTERS` without `$PWD` glob expansion or word-splitting, and update `opts__show_help` to document `profile-load [FILTER...]`, `. <(/path/to/shimmer profile-load)`, `eval "$(/path/to/shimmer profile-load)"`, and active integrity modes (`halt`, `skip`, `warn`). Verify with updated tests in `test/unit/lib/opts.bats`.
- [x] 2.2 Update `lib/main.sh` to dispatch `profile-load` in the early read-only branch alongside `list` and `dir list` without resolving `CMD__TARGET_DIR` or acquiring writer locks, and verify with `bats test/unit/lib/main.bats`.

## 3. Implement `lib/profile_load.sh` and Bundle

- [x] 3.1 Create `lib/profile_load.sh` implementing `profile_load__run` and helpers for: missing `manifest.tsv` no-op, `manifest__verify_snapshot` self-integrity check (rejecting legacy sidecars with `shimmer cksum` guidance), `halt`/`skip`/`warn` modes with retired `auto-update` stderr warning and `warn` fallback, prefix-vs-glob `[FILTER...]` matching with logical OR and scoped verification of matched `P` entries, `sort -Vf`/`sort -f` ordering with canonical `real_path` deduplication, pure `. '<target>'` emission in normal mode, isolated pre/post hook subshell wrappers, and flat `timed`/`paused` debug wrappers with `/dev/tty`-or-stdin prompting and targeted `_shimmer_*` teardown.
- [x] 3.2 Add `profile_load` before `main` in `scripts/build.sh`, rebuild `bin/shimmer` with `mise run build`, and add unit tests in `test/unit/lib/profile_load.bats` covering missing manifest, tamper halt, legacy rejection, `auto-update` degradation, prefix/glob/multi-filter OR matching, scoped verification, quote preservation, hooks, `timed`, `paused` (continue/cancel + teardown), and normal-mode zero caller leakage. Verify with `bats test/unit/lib/profile_load.bats`.

## 4. Remove Standalone Loader and Special-Casing

- [x] 4.1 Remove `profile.d/load-manifest.sh` and delete the `load-manifest.sh` -> `shimmer--load-manifest.sh` special case from `lib/link.sh`, then rebuild `bin/shimmer` with `mise run build`. Verify stale `shimmer--load-manifest.sh` pruning and removal of special-case naming in `test/unit/lib/link.bats` and `test/integration/02_collisions.bats`.
- [x] 4.2 Update `test/test_helper.bash` to stop copying `profile.d/load-manifest.sh`, and update `test/integration/01_cli_modes.bats`, `test/integration/04_manifest_loader.bats`, `test/integration/eval_stream.bats`, and `test/integration/path_delta.bats` to test `shimmer profile-load` via both `eval "$(...)"` and `. <(...)` (where supported by the test shell). Verify with `bats -r test`.

## 5. Tooling, Release Workflow, Sandbox, and Documentation

- [x] 5.1 Remove `profile.d/load-manifest.sh` from `.mise.toml` `lint`, `fmt`, and `lint:fmt` commands, and from `.github/workflows/release.yml` (`SHA256SUMS`, `gh release create` assets, and Release PR body). Verify with `mise run lint` and `mise run lint:fmt`.
- [x] 5.2 Remove `COPY profile.d/load-manifest.sh` from `dockerfile.sandbox` and update `sandbox/scenarios/04-manifest-and-debug/{README.md,run.sh,verify.sh}` to demonstrate and verify `shimmer profile-load` with `SHIMMER_DEBUG_MODE=timed` and `SHIMMER_INTEGRITY_MODE=halt`. Verify scenario scripts pass `shellcheck` and `shfmt`.
- [x] 5.3 Update `README.md`, `CONTRIBUTING.md`, and `docs/index.html` to document single-binary installation, `. <(/path/to/shimmer profile-load)` (with POSIX `eval "$(/path/to/shimmer profile-load)"` fallback), `[FILTER...]` usage, retired `auto-update` / legacy sidecar migration notes, and `v2` contract bump. Verify with `mise run lint:md`.

## 6. Full Verification

- [x] 6.1 Run `mise run build && mise run ci` and confirm zero lint, formatting, markdownlint, bundle drift, Bats, and OpenSpec validation errors.
- [x] 6.2 Run `mise run sandbox:verify` (when Docker is available) and confirm all four sandbox scenarios pass, including `04-manifest-and-debug` using `shimmer profile-load`.
- [x] 6.3 Run `mise run ci::docker` (when Docker is available) and confirm the multi-shell matrix (`bash`, `dash`, `ksh`/`mksh`, `yash`) passes for `profile-load` and stream evaluation.

## Workflow follow-up

- Open the PR with a breaking Conventional Commit title (for example, `feat!: replace load-manifest.sh with shimmer profile-load`) so `scripts/next-version.sh` computes `v2.<YYYYMM>.0`.
- Archive the change via `/openspec-archive-change` after implementation and review are complete.
