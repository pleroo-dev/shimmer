# Spec Delta

## MODIFIED Requirements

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
