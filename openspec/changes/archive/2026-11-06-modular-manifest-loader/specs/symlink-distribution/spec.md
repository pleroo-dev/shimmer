# Spec Delta: symlink-distribution

## MODIFIED Requirements

### Requirement: Self-Hosting Source Directory Resolution

When `shimmer` is executed from a `bin` directory (matching `*/bin/shimmer`),
`SOURCE_DIR` SHALL resolve to two directory levels above (`bin/../..`) to target
the repository root, enabling self-packaging and self-linking of both the
`shimmer` executable and the `load-manifest.sh` profile loader.

#### Scenario: Invoking shimmer from a bin directory

- **WHEN** the script is executed from `<repo>/shimmer/bin/shimmer` or a symlink
  resolving to it
- **THEN** `SOURCE_DIR` resolves to `<repo>` and discovers all sibling packages
  alongside the `shimmer` package itself

#### Scenario: Self-linking shimmer executable

- **WHEN** `shimmer/bin/shimmer` is present in a repository containing packages
- **THEN** a relative symlink named `shimmer` is created under
  `${TARGET_DIR}/bin/` pointing to the source `shimmer/bin/shimmer`

#### Scenario: Self-linking shimmer profile loader

- **WHEN** `shimmer/profile.d/load-manifest.sh` is present in the repository
- **THEN** a relative symlink named `shimmer--load-manifest.sh` is created under
  `${TARGET_DIR}/profile.d/` pointing to the source loader script
