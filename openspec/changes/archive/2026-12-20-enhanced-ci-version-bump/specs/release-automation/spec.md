# Spec Delta

## ADDED Requirements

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
