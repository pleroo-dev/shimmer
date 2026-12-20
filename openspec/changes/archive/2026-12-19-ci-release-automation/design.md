# Design

## Context

See [proposal.md](file:///home/agent/workspace/shimmer/openspec/changes/ci-release-automation/proposal.md) for motivation and scope, and `specs/` for behavioral contracts.

Current constraints on the ground:
- `.github/workflows/ci.yml` runs `mise run ci` on pushes and PRs to `main`, but does not validate PR titles, run `mise run ci:all` (Docker multi-shell matrix), or publish releases.
- `bin/shimmer` is a tracked, byte-deterministic POSIX `sh` bundle produced by `scripts/build.sh` and verified via `scripts/build.sh --check` in CI.
- All maintained shell scripts follow `shell-standards` (POSIX `sh`, `test` rather than `[`, `shellcheck -s sh`, `shfmt -ln posix -i 2 -ci`, `gengetoptions` parser generation).
- The repository has zero git tags, 8 refactored Conventional Commit milestones (zero `WIP` commits on `mark-laptop.local`, original history preserved locally on `wip-backup/mark-laptop.local`), and 17 archived OpenSpec changes across three waves (`2026-11-06`, `2026-11-26`, `2026-12-19`).
- `.markdownlint-cli2.yaml` checks repository markdown with `MD024` (`siblings_only: true`) and disables `MD013`, `MD022`, `MD032`, `MD033`.

## Goals / Non-Goals

**Goals:**
- Produce SemVer 2.0-valid, monotonically sortable Contract+CalVer tags (`v<CONTRACT>.<YYYYMM>.<N>`).
- Keep `bin/shimmer` deterministic and self-describing via a tracked `VERSION` file embedded at build time.
- Automate changelog drafting and Release PR preparation using `git-cliff`, gated by standard CI before merge and `mise run ci:all` before tagging.
- Establish a clean tag horizon at the baseline release without backfilling tags onto pre-baseline commits.

**Non-Goals:**
- Backfilling tags onto pre-baseline commits.
- Writing or maintaining a custom OpenSpec Markdown scraper for ongoing changelog generation.
- Maintaining moving floating major alias tags (`v1`, `v2`) in this iteration.
- Publishing packages to external registries (Homebrew, Aqua, npm).

## Decisions

### 1. Tag format: `v<CONTRACT>.<YYYYMM>.<N>`
Concatenating `YYYYMM` into the middle numeric identifier keeps every tag strictly SemVer 2.0 valid (no leading zeros like `2026.01`), enables native range pinning (`mise`, `aqua`, `^1`), and sorts cleanly under `git tag --sort=v:refname` and `sort -V`. Monthly granularity keeps tags compact while `<N>` handles multiple releases in a month.
- *Alternatives considered*: Pure CalVer (`v2026.12.0` fails SemVer 2.0 leading-zero rules and hides breaking changes); date-first with contract metadata (`v2026.12.19+c1` ignores contract epoch in SemVer precedence); daily `YYYYMMDD` (noisier, easy to switch to before the first tag if preferred).

### 2. Pure POSIX `scripts/next-version.sh`
A small POSIX `sh` script computes the next version without adding Python/Node runtime dependencies (replacing the commented-out `pypi:calver` line in `.mise.toml`). It validates tag syntax `^v[0-9]+\.[0-9]{6}\.[0-9]+$`, detects breaking changes from commit headers/footers in `<since-ref>..HEAD`, and accepts `--last-tag`, `--date YYYYMM`, `--breaking`, and `--since-ref` flags so Bats unit tests exercise every branch deterministically.
- *Alternatives considered*: `pypi:calver` (does not model contract epochs or breaking detection); `release-please` (opinionated around pure SemVer bump rules rather than Contract+CalVer).

### 3. Tracked `VERSION` file + build-time injection in `scripts/build.sh`
`scripts/build.sh` reads and validates `VERSION` (`<CONTRACT>.<YYYYMM>.<N>`, no leading `v`), then emits `readonly SHIMMER_VERSION='<value>'` into the generated `bin/shimmer` header before concatenating `lib/*.sh`. `lib/opts.sh` defines `-V`/`--version` via `gengetoptions` and prints `shimmer ${SHIMMER_VERSION:-dev}` so unit tests sourcing `lib/opts.sh` directly remain clean. `scripts/build.sh --check` remains byte-identical across machines, git states, and presence/absence of `shfmt`.
- *Alternatives considered*: Computing version with `git describe` at build time (breaks reproducibility from source tarballs and causes drift between clean builds and commits).

### 4. Release-PR workflow with `git-cliff`
A living Release PR keeps `main` branch-protection friendly and lets `mise run ci` (including `markdownlint-cli2` and `scripts/build.sh --check`) validate `VERSION`, `bin/shimmer`, and `CHANGELOG.md` before tagging, while giving a maintainer a chance to polish prose or correct an accidental breaking bump. `cliff.toml` uses a Keep a Changelog template with a `<!-- next-header -->` marker so `git-cliff --unreleased --prepend CHANGELOG.md` preserves the one-off baseline entry cleanly.
- *Alternatives considered*: Direct bot push + tag on `main` (clashes with branch protection and cannot validate generated `CHANGELOG.md` pre-merge); OpenSpec-only scraping (requires custom parser/linter glue for free-form proposal Markdown and still misses housekeeping vs. user-facing classification).

### 5. Conventional Commit PR title check + squash merges
Validating PR titles in `.github/workflows/ci.yml` allows contributors to keep committing `WIP` checkpoints freely on working branches while ensuring every squash-merged commit on `main` follows Conventional Commits. That gives `git-cliff` and `scripts/next-version.sh` a reliable signal stream starting after the baseline tag.
- *Alternatives considered*: Requiring every branch commit to be Conventional (unnecessary friction for `WIP` development); manual-only release notes (higher recurring effort).

### 6. Two-stage `.github/workflows/release.yml`

```text
  push to main (non-release) / workflow_dispatch
    --> prepare-release-pr job
        - runs scripts/next-version.sh + git-cliff --prepend CHANGELOG.md
        - updates VERSION, runs mise run build & mise run ci
        - opens/updates Release PR (branch: release/next, title: chore(release): v<VER>)

  push to main (commit message starts with "chore(release): v")
    --> publish-release job
        - verifies tag v<VER> does not already exist
        - runs mise run ci:all (full Docker multi-shell matrix gate)
        - creates annotated tag v<VER> and pushes it
        - generates SHA256SUMS for bin/shimmer and profile.d/load-manifest.sh
        - runs gh release create with extracted notes + attached assets
```

## Risks / Trade-offs

- **`GITHUB_TOKEN` PRs do not trigger `pull_request` CI checks** → Support an optional `RELEASE_PR_TOKEN` repository secret (fine-grained PAT or GitHub App token) in `prepare-release-pr`, falling back to `GITHUB_TOKEN` with a clear documented note.
- **Accidental `!:` in a squash PR title bumping `<CONTRACT>`** → The Release PR is a mandatory human review gate; maintainers can adjust `VERSION` and rebuild `bin/shimmer` (or re-run `workflow_dispatch`) before merging.
- **Generated `CHANGELOG.md` failing `markdownlint-cli2`** → Tailor `cliff.toml` templates to `.markdownlint-cli2.yaml` (`MD024` siblings-only) and validate via `mise run lint:md` inside the Release PR.
- **Clock skew / duplicate tag race** → `scripts/next-version.sh` exits non-zero when target `YYYYMM < prev_ym`; `publish-release` checks `git rev-parse "refs/tags/v${VERSION}"` and exits cleanly without overwriting existing releases.
- **Stale `bin/shimmer` if `VERSION` is edited manually** → `scripts/build.sh --check` in `mise run ci` catches any mismatch between `VERSION` and the bundled executable.

## Migration Plan

1. Force-push the refactored `mark-laptop.local` history to `main` once reviewed (`git push --force-with-lease origin main`) and land the implemented `ci-release-automation` change on `main`.
2. Set `VERSION` to `1.202612.0`, rebuild `bin/shimmer` via `mise run build`, and generate the inaugural `CHANGELOG.md` entry directly via `git-cliff --tag v1.202612.0 -o CHANGELOG.md` from the clean milestone history.
3. Run `mise run ci:all` to verify the baseline across all POSIX shells.
4. Create and push annotated tag `v1.202612.0` and publish the inaugural GitHub Release. Subsequent merges to `main` flow automatically through `prepare-release-pr` -> review/merge -> `publish-release`.
5. *Rollback*: If the release workflow misbehaves, disable `.github/workflows/release.yml` (or revert its PR) without affecting runtime behavior or existing tags. The pre-rewrite history remains recoverable via `wip-backup/mark-laptop.local` until deleted.
