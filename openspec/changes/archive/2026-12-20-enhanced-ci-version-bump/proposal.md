# Proposal

## Why

Release preparation failed after the baseline tag became visible to a version test that accidentally read real commit history. A manual bump did not resolve the failure and put `VERSION` ahead of the version calculated from the published tag, while the changelog remained at the baseline.

## What Changes

- Isolate version tests from the checkout's tags and commits, including when CI has full history.
- Keep the automated Release PR responsible for updating `VERSION`, rebuilding `bin/shimmer`, and generating the changelog entry together.
- Add an opt-in, read-only `mise run release:check` and run the same check in Release PR CI. Show the base and expected tags, and report mismatches among the expected tag, Release PR title, `VERSION`, generated binary, and changelog.
- Leave ordinary commits and PRs free of release-specific hooks and checks. Keep the existing version scheme and gated publication flow.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `release-automation`: Add local and CI checks for prepared releases without changing how releases are versioned or published.

## Impact

Affects version-script Bats fixtures, mise release tasks, the Release PR preparation and validation workflows, and contributor documentation. No runtime CLI changes or new tools are needed. Existing tags and published releases are not changed.
