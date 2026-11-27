# Source Management Specification

## Purpose

Manages persistent package source directories in sources.list, supporting directory addition, removal, and listing with canonical path resolution and automated symlink reconciliation.

## Requirements

### Requirement: Persistent Sources Configuration File

Configured package source directories SHALL be resolved preferentially from
`${XDG_CONFIG_HOME:-${HOME}/.config}/shimmer/sources.list` when present, falling
back to `${STATE_DIR}/shimmer/sources.list`. The configuration file SHALL support
section headers `[sources]` and `[aliases]`, ignoring comments and blank lines.
Each entry under `[sources]` SHALL support `path=<path>` (with `~` expanding to `${HOME}`)
and optional attributes `sequence=<int>` (default `50`) and `prefix=<string>`.

#### Scenario: Reading configured sources
- **WHEN** `sources.list` contains multiple realpath entries
- **THEN** each non-empty entry is processed as an active package source root directory

#### Scenario: Handling blank lines or whitespace
- **WHEN** `sources.list` contains blank lines or trailing whitespace
- **THEN** blank lines and trailing whitespace are ignored during source resolution

#### Scenario: Reading declarative sources configuration
- **WHEN** `${XDG_CONFIG_HOME}/shimmer/sources.list` contains a `[sources]` section
- **THEN** each entry is parsed for `path`, optional `sequence`, and optional `prefix` attributes

#### Scenario: Fallback to legacy state sources list
- **WHEN** `${XDG_CONFIG_HOME}/shimmer/sources.list` is missing and `${STATE_DIR}/shimmer/sources.list` exists
- **THEN** entries are read as newline-delimited paths with default `sequence=50`

#### Scenario: Handling tilde expansion in paths
- **WHEN** a source path entry starts with `~/`
- **THEN** `~` is expanded to `${HOME}` before resolving directory realpaths

### Requirement: Directory Addition

The CLI SHALL support `shimmer dir add` (and alias `shimmer dir a`) to validate,
canonicalize, deduplicate, and persist source directories. Positional arguments
without keys SHALL be inferred as `path=<val>`, and explicit attributes
(`path=`, `sequence=`, `prefix=`) SHALL be parsed and written to `sources.list`.
If `sources.list` is in legacy flat format without section headers, it SHALL be
upgraded to include `[sources]` before appending entries.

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

### Requirement: Directory Listing

The CLI SHALL support `shimmer list` (and aliases `ls`, `l`, along with `shimmer dir list`)
to display all configured source roots along with their active `sequence` and `prefix` attributes,
as well as discovered package candidates.

#### Scenario: Listing configured sources
- **WHEN** `shimmer list` or `shimmer dir list` is invoked and `sources.list` contains entries
- **THEN** configured paths are printed to `stdout` line by line and the command exits with status 0

#### Scenario: Listing when no sources are configured
- **WHEN** `shimmer list` or `shimmer dir list` is invoked and `sources.list` is empty or missing
- **THEN** the command outputs a notice that no sources are configured and exits with status 0

#### Scenario: Listing configured sources with metadata
- **WHEN** `shimmer list` is invoked and sources have configured sequence and prefix attributes
- **THEN** each configured source path is printed to `stdout` along with its `sequence` and `prefix` metadata

### Requirement: Empty Sources Diagnostics

When apply or cksum mode is invoked with an empty or missing `sources.list`, the CLI SHALL halt cleanly and output guidance to configure a source directory.

#### Scenario: Invoking apply with no configured sources
- **WHEN** `shimmer` or `shimmer apply` is invoked and `sources.list` has no valid entries
- **THEN** an error message is emitted to `stderr` indicating no sources are configured, suggesting `shimmer dir add <path>`, and exiting with a non-zero status

### Requirement: Unmounted or Missing Source Resilience

When an existing entry in `sources.list` does not exist on disk at runtime, the CLI SHALL emit a diagnostic warning to `stderr` and continue processing remaining valid sources without aborting.

#### Scenario: One missing directory among configured sources
- **WHEN** `sources.list` contains an unmounted directory alongside valid directories
- **THEN** a warning identifying the missing path is printed to `stderr` and symlinks for the valid directories are processed successfully
