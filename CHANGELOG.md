# Changelog

All notable changes to `shimmer` are documented in this file.

Versioning uses SemVer 2.0-compatible Contract+CalVer (`v<CONTRACT>.<YYYYMM>.<N>`).

<!-- next-header -->

## [v2.202612.0] - 2026-12-20

### Breaking Changes

- Replace the standalone loader with shimmer profile-load (#4)

### Fixed

- **release:** Automate version bumps (#5)

### Maintenance

- Bump version

## [v1.202612.0] - 2026-12-20

### Added

- **link:** Implement sequence-ordered profile naming and default source prefixes
- **tooling:** Harden concurrency, add Docker shell matrix, and publish docs site
- Modularize shimmer libraries, persistent sources, and refactor overlays
- **manifest:** Add modular manifest loader and size-thresholded integrity checks
- Initial shimmer symlink manager and OpenSpec baseline

### Fixed

- **runtime:** Harden runtime integrity, locking, link naming, and tooling
- **manifest:** Probe active stat binary capabilities instead of uname -s

### Maintenance

- **re-release:** V1.202612.0 (#2)
- Prepare for initial relaase
- **ci:** Add contributor workflow, GitHub Actions CI, and modular Bats suite

<!-- -->
