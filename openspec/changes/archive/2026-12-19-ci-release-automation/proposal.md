# Proposal

## Why

`shimmer` currently runs only `mise run ci` in `.github/workflows/ci.yml`, has zero git tags, no `CHANGELOG.md`, no automated release workflow, and no `--version` flag. Pure SemVer hides release chronology while pure CalVer hides breaking contract changes (CLI flags/modes, link naming, `manifest.tsv` format, `sources.list` grammar, and `load-manifest.sh` environment variables). Prior to cutting the baseline tag, the 22-commit pre-release `WIP` history has been refactored into 8 clean Conventional Commit milestones aligned with the shipped OpenSpec archive waves, allowing `git-cliff` to generate the inaugural `CHANGELOG.md` directly from git history before establishing the ongoing `<last-tag>..HEAD` horizon.

## What Changes

- **Unified Contract + CalVer Tagging (`v<CONTRACT>.<YYYYMM>.<N>`)**: Adopt a SemVer 2.0-compatible, epoch-prefixed CalVer scheme (for example `v1.202612.0` -> `v1.202612.1` -> `v1.202701.0`, bumping `<CONTRACT>` to `v2.<YYYYMM>.0` on breaking contract changes). Concatenating `YYYYMM` avoids SemVer 2.0 leading-zero violations and supports native major-range pinning (`mise`, `aqua`, `^1`). Defaults to Contract `1` baseline and monthly `YYYYMM` granularity (adjustable to daily `YYYYMMDD` or a `v0` baseline before specs and design lock).
- **Release-PR Workflow & Automated Changelog**: Add a GitHub Actions release workflow using `git-cliff` (pinned in `.mise.toml`) to open or update a Release PR on merges to `main`, drafting `CHANGELOG.md`, bumping the tracked version file, and rebuilding `bin/shimmer` so standard CI (`mise run ci`, `markdownlint-cli2`, `scripts/build.sh --check`) validates every release prior to merge. Merging the Release PR gates on `mise run ci:all` (including the multi-shell Docker matrix) and publishes the immutable git tag and GitHub Release assets (`bin/shimmer`, `profile.d/load-manifest.sh`, and checksums).
- **Conventional Commit PR Hygiene**: Enforce Conventional Commit PR titles targeting `main` (paired with squash merges) so contributors can keep making `WIP` checkpoint commits on working branches while `main` retains a clean commit stream that drives breaking-change detection via `!:` / `BREAKING CHANGE:` (or an explicit `breaking` label).
- **Deterministic Embedded CLI Version**: Store the release version in a tracked source file consumed by `scripts/build.sh` and expose `shimmer --version` / `-V` in `lib/opts.sh` while preserving byte-identical deterministic bundling verified by `scripts/build.sh --check`.
- **Initial Baseline Release Bootstrap**: Generate the inaugural `CHANGELOG.md` entry for `v1.202612.0` directly via `git-cliff` from the refactored Conventional Commit milestones and cut the baseline release tag on `main`, without backfilling tags onto pre-baseline commits.

## Capabilities

### New Capabilities

- `release-automation`: Unified Contract+CalVer version calculation, breaking-change signaling, Release-PR lifecycle, automated `CHANGELOG.md` generation, one-off initial baseline seed, and gated GitHub Release publication.

### Modified Capabilities

- `developer-tooling`: Pin changelog/release tooling (`git-cliff`) and release helper tasks in `.mise.toml`, lint `CHANGELOG.md` with `markdownlint-cli2`, add a Conventional Commit PR title check in CI, and gate releases on `mise run ci:all`.
- `symlink-distribution`: Add `--version` / `-V` option and help documentation backed by the deterministically embedded release version.

## Impact

- **CI workflows**: `.github/workflows/ci.yml` and new `.github/workflows/release.yml`.
- **Tooling & build**: `.mise.toml`, `cliff.toml`, tracked `VERSION` (or `lib/version.sh`), `scripts/build.sh`, and a release version helper script under `scripts/`.
- **CLI & docs**: `lib/opts.sh`, `lib/main.sh`, bundled `bin/shimmer`, `CHANGELOG.md`, `CONTRIBUTING.md`, `README.md`, and Bats tests covering version output and tag calculation.
- **Compatibility**: Non-breaking additive change establishing Contract 1 release automation.
