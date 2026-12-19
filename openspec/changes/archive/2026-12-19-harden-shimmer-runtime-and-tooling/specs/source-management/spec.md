# Spec Delta

## MODIFIED Requirements

### Requirement: Persistent Sources Configuration File

Shimmer SHALL prefer `${XDG_CONFIG_HOME:-${HOME}/.config}/shimmer/sources.list`, falling back to `${STATE_DIR}/shimmer/sources.list`. It SHALL support `[sources]`, `[aliases]`, comments, blank lines, `path=`, optional `sequence=` (default `50`), and optional `prefix=`. All commands SHALL interpret entries consistently. A written path MUST round-trip unchanged through the registry grammar; delimiters inside quoted values are literal.

#### Scenario: Reading configured sources
- **WHEN** `sources.list` contains multiple realpath entries
- **THEN** each non-empty entry is processed as an active package source root

#### Scenario: Handling blank lines or whitespace
- **WHEN** `sources.list` contains blank lines or trailing whitespace
- **THEN** they are ignored outside values

#### Scenario: Reading declarative sources configuration
- **WHEN** `${XDG_CONFIG_HOME}/shimmer/sources.list` contains a `[sources]` section
- **THEN** each entry is parsed for its path, sequence, and prefix

#### Scenario: Fallback to legacy state sources list
- **WHEN** the configuration registry is missing and the legacy state registry exists
- **THEN** legacy flat entries are read as newline-delimited paths with default `sequence=50`

#### Scenario: Handling tilde expansion in paths
- **WHEN** a path starts with `~/`
- **THEN** `~` expands to `${HOME}` before directory canonicalization

#### Scenario: Round-tripping a path with a comma
- **WHEN** `dir add` registers an existing directory with a comma in its name
- **THEN** list and apply use that exact directory, and `dir rm` removes its exact entry

### Requirement: Directory Addition

`shimmer dir add` (alias `dir a`) SHALL validate and canonicalize the entire batch before modifying `sources.list`. It SHALL infer positional paths, support explicit `path=`, `sequence=`, and `prefix=`, deduplicate by exact canonical path, and upgrade flat registries to `[sources]` when adding entries. A validated batch SHALL be persisted together before apply.

#### Scenario: Successfully adding a source directory
- **WHEN** `shimmer dir add /path/to/pkgs` is invoked for a valid directory
- **THEN** its canonical path is appended and apply runs

#### Scenario: Adding multiple source directories
- **WHEN** two valid directories are passed in one invocation
- **THEN** both are persisted before apply runs

#### Scenario: Idempotent addition of existing source
- **WHEN** an already registered canonical path is added again
- **THEN** the entry is not duplicated and apply proceeds

#### Scenario: Error when adding non-existent directory
- **WHEN** any directory in the batch is invalid, including one after a valid directory
- **THEN** the command reports the invalid entry and exits non-zero without changing the registry or running apply

#### Scenario: Adding directory with positional path inference
- **WHEN** a valid directory is passed without keys or attributes
- **THEN** it is saved with default `sequence=50` and apply runs

#### Scenario: Adding directory with explicit sequence and prefix attributes
- **WHEN** `shimmer dir add ~/work/tools sequence=10 prefix=work` is used, including with supported attribute aliases
- **THEN** the entry persists the canonical path and the specified sequence and prefix

#### Scenario: Migrating legacy flat sources list on add
- **WHEN** a valid new directory is added to a flat registry
- **THEN** the previous entries are retained under `[sources]` and the new entry is appended

#### Scenario: Adding a path that prefixes another source path
- **WHEN** `source-one` is registered and the sibling `source` is added
- **THEN** both canonical paths are registered separately

### Requirement: Directory Removal

`shimmer dir remove <path>...` (aliases `dir rm` and `dir r`) SHALL match exact canonical paths using the same registry grammar as addition and discovery. It SHALL preserve unrelated entries and run apply to prune owned links originating from removed sources.

#### Scenario: Successfully removing a source directory
- **WHEN** `shimmer dir rm /path/to/pkgs` matches a registered canonical path
- **THEN** that entry is removed and apply prunes its owned orphan links

#### Scenario: Removing an unconfigured source directory
- **WHEN** `shimmer dir rm /path/to/unconfigured` finds no match
- **THEN** the registry remains unchanged, a notice is emitted, and apply executes

#### Scenario: Removing a source stored with tilde prefix
- **WHEN** the registry contains `path=~/my-tools` and removal uses either the tilde spelling or the canonical absolute path
- **THEN** the matching entry is removed
