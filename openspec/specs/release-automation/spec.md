# Release Automation Specification

## Purpose

Establishes unified Contract+CalVer versioning, breaking-change detection, PR commit hygiene, automated Release-PR changelog drafting, one-off baseline seeding, and multi-shell gated GitHub Release publication for `shimmer`.

## Requirements

### Requirement: Unified Contract and CalVer Tagging

Release versions SHALL follow `v<CONTRACT>.<YYYYMM>.<N>` using SemVer 2.0-valid non-negative integer segments without leading zeros. The baseline contract SHALL start at `1`, `<N>` SHALL increment within the same `YYYYMM` and reset to `0` on a new month or contract bump, and calendar regressions SHALL fail.

#### Scenario: First baseline release with no prior tags
- **WHEN** version calculation runs with no existing release tags and date `202612`
- **THEN** it outputs `v1.202612.0`

#### Scenario: Subsequent non-breaking release in the same month
- **WHEN** the latest tag is `v1.202612.0`, the date is `202612`, and no breaking change is signaled
- **THEN** it outputs `v1.202612.1`

#### Scenario: Non-breaking release in a new calendar month
- **WHEN** the latest tag is `v1.202612.1`, the date is `202701`, and no breaking change is signaled
- **THEN** it outputs `v1.202701.0`

#### Scenario: Breaking contract bump resets monthly counter
- **WHEN** the latest tag is `v1.202612.1`, the date is `202703`, and a breaking change is signaled
- **THEN** it outputs `v2.202703.0`

#### Scenario: Rejecting calendar regression
- **WHEN** the latest tag is `v1.202612.0` and the target date is `202611`
- **THEN** version calculation exits non-zero with a diagnostic on `stderr`

### Requirement: Breaking Contract Change Detection

Version calculation SHALL increment `<CONTRACT>` when any commit since the previous tag uses Conventional Commit breaking syntax (`!:` in header or `BREAKING CHANGE:` / `BREAKING-CHANGE:` footer) or when an explicit breaking override is supplied; otherwise `<CONTRACT>` SHALL remain unchanged.

#### Scenario: Breaking change via bang commit header
- **WHEN** a commit since the previous tag has a header such as `feat!: change manifest format`
- **THEN** `<CONTRACT>` increments by 1 and `<N>` resets to `0`

#### Scenario: Breaking change via commit footer
- **WHEN** a commit since the previous tag contains a `BREAKING CHANGE:` or `BREAKING-CHANGE:` footer
- **THEN** `<CONTRACT>` increments by 1 and `<N>` resets to `0`

#### Scenario: Breaking change via explicit override
- **WHEN** the caller passes the explicit breaking override flag
- **THEN** `<CONTRACT>` increments by 1 even when no commit uses breaking syntax

#### Scenario: Non-breaking commits preserve contract epoch
- **WHEN** all commits since the previous tag are non-breaking (for example `feat:`, `fix:`, `docs:`, `chore:`) and no override is set
- **THEN** `<CONTRACT>` stays unchanged

### Requirement: Conventional Commit Pull Request Hygiene

Pull requests targeting `main` SHALL validate their PR title against Conventional Commits syntax (type, optional scope, optional `!`, colon, and description) so squash-merged commits on `main` stay structured while contributors may keep `WIP` checkpoint commits on development branches.

#### Scenario: Valid Conventional Commit PR title passes
- **WHEN** a pull request targeting `main` has title `fix(lock): guard stale pid reclamation`
- **THEN** the PR title check passes

#### Scenario: Breaking PR title with bang passes
- **WHEN** a pull request targeting `main` has title `feat!: embed manifest checksum`
- **THEN** the PR title check passes

#### Scenario: Non-conventional PR title fails CI
- **WHEN** a pull request targeting `main` has title `WIP` or `update stuff`
- **THEN** the PR title check fails with guidance on the expected Conventional Commit format

### Requirement: Release Pull Request and Automated Changelog

Non-release pushes to `main` SHALL compute the next version, update `VERSION`, rebuild `bin/shimmer`, prepend unreleased notes since the prior tag into `CHANGELOG.md`, and open or update a single living Release PR validated by standard CI before any tag is created.

#### Scenario: Opening or updating a Release PR on merge to main
- **WHEN** a non-release commit merges into `main` with releasable changes since the previous tag
- **THEN** the workflow updates `VERSION`, regenerates `bin/shimmer`, prepends the draft entry to `CHANGELOG.md`, and opens or updates the Release PR

#### Scenario: Skipping Release PR creation for release commits or no releasable changes
- **WHEN** the push to `main` is a merged Release PR commit or contains no releasable changes since the prior tag
- **THEN** no new Release PR is opened or modified

#### Scenario: Validating Release PR before merge
- **WHEN** the Release PR is opened or updated
- **THEN** standard CI runs lint, formatting, markdownlint on `CHANGELOG.md`, `scripts/build.sh --check`, and Bats tests against the Release PR before merge

### Requirement: Gated GitHub Release Publication

When a Release PR merges into `main`, the release workflow SHALL pass `mise run ci:all` (including the Docker multi-shell matrix), verify the target tag does not already exist, create an annotated tag `v<VERSION>`, and publish a GitHub Release with release notes, `bin/shimmer`, and `SHA256SUMS`.

#### Scenario: Publishing release after full multi-shell gate passes
- **WHEN** a Release PR commit lands on `main` and `mise run ci:all` passes
- **THEN** the workflow tags `v<VERSION>`, generates `SHA256SUMS` covering `bin/shimmer`, and publishes the GitHub Release attaching `bin/shimmer` and `SHA256SUMS`

#### Scenario: Aborting publication when ci:all fails
- **WHEN** `mise run ci:all` fails during release publication
- **THEN** no git tag or GitHub Release is created and the workflow exits non-zero

#### Scenario: Skipping publication when tag already exists
- **WHEN** tag `v<VERSION>` already exists in the repository
- **THEN** publication exits without overwriting the existing tag or release

### Requirement: Initial Baseline Release Bootstrap

Initial adoption SHALL generate the inaugural `CHANGELOG.md` entry for `v1.<YYYYMM>.0` directly via `git-cliff` from the refactored Conventional Commit baseline history and anchor the `v1.<YYYYMM>.0` tag on `main` without backfilling tags onto pre-baseline commits.

#### Scenario: Generating baseline changelog from refactored history
- **WHEN** the initial baseline release is bootstrapped for `v1.202612.0`
- **THEN** `CHANGELOG.md` is generated directly from the refactored Conventional Commit milestones and pre-baseline commits remain untagged behind the `v1.202612.0` tag

#### Scenario: Subsequent release scans only commits after baseline tag
- **WHEN** a new change merges after `v1.202612.0` is tagged
- **THEN** changelog generation and version calculation inspect only `v1.202612.0..HEAD`

### Requirement: Read-Only Release Preflight

The project SHALL provide `mise run release:check` to validate a prepared release against the release history feeding `main`. It SHALL report the base and expected tags, require the intended Release PR title, `VERSION`, bundled executable, and newest changelog entry to agree with the expected tag, and fail with an actionable diagnostic on missing inputs, insufficient history, or mismatches. It SHALL NOT modify files, create refs, or publish a release.

#### Scenario: Consistent breaking release

- **WHEN** the base tag is `v1.202612.0`, the mainline has an unreleased breaking commit, the release month is December 2026, and the prepared release artifacts and title all match `v2.202612.0`
- **THEN** the check reports the base and expected tags and succeeds without modifying the checkout

#### Scenario: Invalid prepared release

- **WHEN** the intended PR title, `VERSION`, fresh-build comparison, or newest changelog entry disagrees with the calculated release
- **THEN** the check fails and identifies each checked mismatch with its expected value or remediation

#### Scenario: Missing or incomplete release history

- **WHEN** local history is shallow, a needed ref is missing, or no release tag is available and the caller has not explicitly selected a no-tag baseline
- **THEN** the check fails with guidance to supply the required history or confirm an intentional baseline instead of guessing the next version

#### Scenario: Explicit breaking override remains supported

- **WHEN** the release was prepared with the explicit breaking override and that same override is supplied to the check
- **THEN** the expected tag increments the contract version even without breaking commit syntax

### Requirement: Release PR Version Consistency Gate

Standard CI SHALL use the same release preflight for automated Release PRs before merge, with full release history and the PR's actual title and version calculation inputs. It SHALL reject an inconsistent prepared release without running release-specific checks on ordinary PRs.

#### Scenario: Release PR fails on stale version

- **WHEN** a Release PR is opened or updated and its prepared version disagrees with the expected next tag from `main`
- **THEN** its release check fails even if the tracked bundle is internally consistent with `VERSION`

#### Scenario: Ordinary PR continues through standard CI

- **WHEN** a PR targeting `main` is not an automated Release PR
- **THEN** standard CI does not require the PR to carry release metadata or prepare a version bump
