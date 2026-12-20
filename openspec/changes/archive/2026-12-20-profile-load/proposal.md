# Proposal

## Why

Shimmer currently ships a separate 591-line startup loader (`profile.d/load-manifest.sh`) alongside `bin/shimmer`. Because it runs outside the main executable, it duplicates manifest verification, `stat` metadata probing, and `.guard` lock protocols via three `# SYNC CONTRACT` blocks, requires special-case link naming and manifest exclusion, and forces users to install and track a second release asset. Consolidating session startup loading into `shimmer profile-load` eliminates that duplication, shrinks the distribution to a single binary, enables filtered debugging (`shimmer profile-load 00`, `shimmer profile-load '*alias*'`), and simplifies shell startup to `. <(/path/to/shimmer profile-load)` (or `eval "$(/path/to/shimmer profile-load)"` on shells without process substitution).

## What Changes

- **Add `profile-load` command/mode** (`shimmer profile-load [FILTER...]` and `shimmer --mode=profile-load [FILTER...]`) in a new `lib/profile_load.sh` module bundled into `bin/shimmer`, emitting POSIX shell statements to stdout for `. <(/path/to/shimmer profile-load)` (Bash 4+, Zsh, ksh93) and `eval "$(/path/to/shimmer profile-load)"` (POSIX `sh`, `dash`, `mksh`, `yash`, macOS Bash 3.2).
- **Add optional positional `[FILTER...]` operands** matched against profile link basenames (prefix matching when no glob metacharacters are present; POSIX `case` glob matching otherwise; logical OR across multiple filters; per-entry verification scoped to matched `P` entries when filters are provided).
- **Share manifest verification and `stat` probing** by extracting a single snapshot-verification helper in `lib/manifest.sh` used by both `manifest__ownership` and `profile_load__run`, removing all three `# SYNC CONTRACT` duplications across `lib/manifest.sh`, `lib/lock.sh`, and `profile.d/load-manifest.sh`.
- **Keep `profile-load` strictly read-only and lock-free**, bypassing writer locks so concurrent shell startups never contend on locks. Missing `manifest.tsv` is a clean no-op (empty stdout, exit `0`).
- **Preserve hooks and debug telemetry via emitted stream statements**, emitting minimal subshell wrappers for `SHIMMER_PROFILE_PRE_COMMAND`/`SHIMMER_PROFILE_POST_COMMAND` and flat `timed`/`paused` timing/prompt/summary wrappers with targeted `_shimmer_*` teardown when `SHIMMER_DEBUG_MODE` is enabled. Normal mode (no hooks, no debug) emits pure `. '<target>'` lines without touching caller shell state.
- **BREAKING:** Remove standalone `profile.d/load-manifest.sh` from the repository, `bin/shimmer` self-hosting special-cases (`shimmer--load-manifest.sh` naming and manifest exclusion), GitHub Release assets and `SHA256SUMS`, `dockerfile.sandbox`, and `.mise.toml` lint/format lists. Existing self-hosted installs prune previously owned `shimmer--load-manifest.sh` symlinks on the next `shimmer apply`.
- **BREAKING:** Retire `SHIMMER_INTEGRITY_MODE=auto-update` (and its TTY anti-laundering gate and manifest write path). If still configured, `profile-load` emits a warning to `stderr` directing users to `shimmer cksum` and degrades to `warn`.
- **BREAKING:** Remove legacy `manifest.cksum` / `manifest.hash` sidecar fallback; `profile-load` accepts only `#shimmer-manifest-v1` embedded-checksum manifests.
- Bump the contract version to `v2.<YYYYMM>.0` on release via Conventional Commits breaking syntax (`feat!:`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `runtime-integrity`: Replace `load-manifest.sh` with `shimmer profile-load`, add filtered profile loading, remove `auto-update` / anti-laundering gating and legacy sidecar fallback, remove loader exclusion and standalone loader teardown requirements, and specify flat emitted stream behavior for hooks, `halt`, `timed`, and `paused`.
- `symlink-distribution`: Add `profile-load` mode with literal `[FILTER...]` operands to CLI option parsing and help output, and remove `load-manifest.sh` / `shimmer--load-manifest.sh` special-case naming and self-linking requirements.
- `release-automation`: Publish `bin/shimmer` and `SHA256SUMS` only (removing `profile.d/load-manifest.sh` from GitHub Release assets).
- `sandbox-scenarios`: Remove `/opt/shimmer/profile.d/load-manifest.sh` staging and self-linking assertions, and update `04-manifest-and-debug` to exercise `shimmer profile-load`.
- `developer-tooling`: Update `shfmt` and lint scope expectations to reflect removal of the standalone loader script.

## Impact

- **Core code**: New `lib/profile_load.sh`; updates to `lib/manifest.sh`, `lib/lock.sh`, `lib/opts.sh`, `lib/main.sh`, `lib/link.sh`, `scripts/build.sh`, and rebuilt `bin/shimmer`; removal of `profile.d/load-manifest.sh`.
- **CI, release & tooling**: `.mise.toml`, `.github/workflows/release.yml`, `dockerfile.sandbox`, and `sandbox/scenarios/04-manifest-and-debug/*`.
- **Documentation**: `README.md`, `CONTRIBUTING.md`, and `docs/index.html` updated to document `. <(/path/to/shimmer profile-load)` and the portable `eval "$(...)"` fallback.
- **Tests**: New `test/unit/lib/profile_load.bats`; updates to `test/test_helper.bash`, `test/unit/lib/{manifest,opts,link}.bats`, and `test/integration/{01_cli_modes,02_collisions,04_manifest_loader,eval_stream,path_delta}.bats`.
- **Contract / migration**: Breaking `v2` contract bump. Users sourcing `shimmer--load-manifest.sh` switch their shell rc to `. <(/path/to/shimmer profile-load)` (or `eval "$(/path/to/shimmer profile-load)"`); users with pre-v1 sidecar manifests run `shimmer cksum` or `shimmer apply` once; users using `auto-update` run `shimmer cksum` explicitly after updating scripts.
