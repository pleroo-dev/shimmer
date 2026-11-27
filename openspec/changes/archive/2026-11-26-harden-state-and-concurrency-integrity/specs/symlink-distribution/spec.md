# Spec Delta

## MODIFIED Requirements

### Requirement: Process Locking and Concurrency Control

The script SHALL acquire an atomic process lock directory in the state directory
before executing any mutation operations (`dir add`, `dir rm`, `refactor`, or
`apply`), storing its process ID in a `pid` file within the lock directory, and
SHALL release the lock upon termination.

#### Scenario: Successful lock acquisition
- **WHEN** `shimmer` executes any mutation command and no other instance is running for `TARGET_DIR`
- **THEN** it atomically creates `${state_dir}/shimmer-<CKSUM>.lock.d` containing a `pid` file with its process ID, where `<CKSUM>` is derived from `cksum` on `TARGET_DIR`

#### Scenario: Active lock conflict
- **WHEN** another active process holds the lock directory for `TARGET_DIR`
- **THEN** the script outputs an error message to `stderr` and exits with a non-zero status

#### Scenario: Stale lock reclamation
- **WHEN** a lock directory exists but the recorded process ID in its `pid` file is no longer running
- **THEN** the script outputs a reclamation notice to `stderr`, safely takes over the lock directory, and proceeds

### Requirement: Binary Linking and Collision Fallback

Files under `bin` SHALL default to being linked as `${basename}` when the
basename is unique across packages, but MUST fall back to `${pkg}--${basename}`
for all instances if duplicate basenames exist across packages. When falling
back due to a duplicate basename, any pre-existing bare `${basename}` link in
the target directory that resolves to any of the colliding sources MUST be
unlinked.

#### Scenario: Unique binary
- **WHEN** package `foo` provides `bin/foo-thang` and no other package provides `bin/foo-thang`
- **THEN** a relative symlink named `foo-thang` is created in `${TARGET_DIR}/bin/` pointing to `foo/bin/foo-thang`

#### Scenario: Colliding binary across packages
- **WHEN** package `bar` provides `bin/bar-thang` and package `zee` provides `bin/bar-thang`
- **THEN** relative symlinks named `bar--bar-thang` and `zee--bar-thang` are created in `${TARGET_DIR}/bin/`

#### Scenario: Removing pre-existing bare link on collision
- **WHEN** a bare link `${TARGET_DIR}/bin/cmd` already exists pointing to `pkgA/bin/cmd` and a new source introduces `pkgB/bin/cmd`
- **THEN** the bare link `${TARGET_DIR}/bin/cmd` is removed and both `pkgA--cmd` and `pkgB--cmd` are created

## ADDED Requirements

### Requirement: Orphaned Symlink Pruning

During apply mode, the script SHALL inspect destination category directories and
prune any managed symlink whose canonical target resolves into any configured source
directory but is no longer present in discovered candidate packages.

#### Scenario: Pruning symlink when source or package is unconfigured
- **WHEN** a symlink in the target directory points to a package file inside a source that was removed from `sources.list` or deleted from disk
- **THEN** the symlink is removed during apply mode
