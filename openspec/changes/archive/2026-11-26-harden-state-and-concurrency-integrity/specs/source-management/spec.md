# Spec Delta

## MODIFIED Requirements

### Requirement: Directory Addition

The CLI SHALL support `shimmer dir add` (and alias `shimmer dir a`) to validate,
canonicalize, deduplicate, and persist source directories. Positional arguments
without keys SHALL be inferred as `path=<val>`, and explicit attributes
`path=`/`p=`, `sequence=`/`s=`, and `prefix=`/`P=` SHALL be parsed and written to
the active sources configuration file. If the active sources configuration file
exists in legacy flat format without section headers, it SHALL be upgraded to
include a `[sources]` section header before appending entries.

#### Scenario: Successfully adding a source directory
- **WHEN** `shimmer dir add /path/to/pkgs` is invoked with a valid directory
- **THEN** the canonical `realpath` of `/path/to/pkgs` is appended to `sources.list` and apply mode is executed immediately

#### Scenario: Adding multiple source directories
- **WHEN** `shimmer dir add /path/to/pkgs1 /path/to/pkgs2` is invoked
- **THEN** all valid directories are appended to `sources.list` before apply mode is executed

#### Scenario: Idempotent addition of existing source
- **WHEN** `shimmer dir add /path/to/existing` is invoked and the directory is already in `sources.list`
- **THEN** `sources.list` is not duplicated and apply mode proceeds

#### Scenario: Error when adding non-existent directory
- **WHEN** `shimmer dir add /nonexistent/path` is invoked
- **THEN** an error message is emitted to `stderr`, `sources.list` is unchanged, and the command exits with a non-zero status

#### Scenario: Adding directory with positional path inference
- **WHEN** `shimmer dir add /path/to/pkgs` is invoked
- **THEN** it is saved to the active sources file with default `sequence=50` and apply mode is executed

#### Scenario: Adding directory with explicit sequence and prefix attributes
- **WHEN** `shimmer dir add ~/work/tools sequence=10 prefix=work` (or shorthands `s=10 P=work`) is invoked
- **THEN** the entry is saved to the active sources file with `path`, `sequence=10`, and `prefix=work`

#### Scenario: Migrating legacy flat sources list on add
- **WHEN** `shimmer dir add /path/to/new` is invoked on an existing flat `sources.list` file without section headers
- **THEN** the file is structured with `[sources]` and the new entry is appended as `path=/canonical/path ...`

### Requirement: Directory Removal

The CLI SHALL support `shimmer dir remove <path>...` (and aliases `shimmer dir rm` and `shimmer dir r`) to remove source roots from `sources.list` and automatically apply symlink updates to prune orphaned links. Removal matching SHALL expand leading `~` and `~/` in stored paths to match canonical paths.

#### Scenario: Successfully removing a source directory
- **WHEN** `shimmer dir rm /path/to/pkgs` is invoked and the canonical path exists in `sources.list`
- **THEN** the entry is removed from `sources.list` and apply mode is executed to prune owned symlinks originating from that directory

#### Scenario: Removing an unconfigured source directory
- **WHEN** `shimmer dir rm /path/to/unconfigured` is invoked
- **THEN** `sources.list` remains unchanged, a warning or notification is emitted, and apply mode executes cleanly

#### Scenario: Removing a source stored with tilde prefix
- **WHEN** `sources.list` contains `path=~/my-tools` and `shimmer dir rm ~/my-tools` or `shimmer dir rm /absolute/path/to/my-tools` is invoked
- **THEN** the matching entry is removed from `sources.list`
