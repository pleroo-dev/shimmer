# Spec Delta

## MODIFIED Requirements

### Requirement: Persistent Sources Configuration File

Configured sources SHALL resolve from `${XDG_CONFIG_HOME:-${HOME}/.config}/shimmer/sources.list`, falling back to `${STATE_DIR}/shimmer/sources.list`. The file SHALL support `[sources]` and `[aliases]` headers and ignore comments and blank lines. Entries SHALL support `path=<path>`, `sequence=<int>` (default `50`), and `prefix=<string>` (alias `as`). An omitted prefix SHALL default to `<parent>-<basename>` from the canonical source path, or `<basename>` when the parent is `/`.

#### Scenario: Reading configured sources
- **WHEN** `sources.list` contains multiple realpath entries
- **THEN** each non-empty entry is processed as an active package source root directory

#### Scenario: Handling blank lines or whitespace
- **WHEN** `sources.list` contains blank lines or trailing whitespace
- **THEN** blank lines and trailing whitespace are ignored during source resolution

#### Scenario: Reading declarative sources configuration
- **WHEN** `${XDG_CONFIG_HOME}/shimmer/sources.list` contains a `[sources]` section
- **THEN** each entry is parsed for `path`, optional `sequence`, and optional `prefix` or `as` attributes
- **AND** an explicit prefix is distinguished from an inferred one for link naming

#### Scenario: Fallback to legacy state sources list
- **WHEN** `${XDG_CONFIG_HOME}/shimmer/sources.list` is missing and `${STATE_DIR}/shimmer/sources.list` exists
- **THEN** newline-delimited paths are read with default `sequence=50` and inferred prefixes

#### Scenario: Handling tilde expansion in paths
- **WHEN** a source path entry is `~` or starts with `~/`
- **THEN** `~` is expanded to `${HOME}` before resolving directory realpaths

#### Scenario: Inferring a prefix from the canonical source path
- **WHEN** an entry resolves to `/work/tools` and omits `prefix` and `as`
- **THEN** its active prefix is `work-tools`

#### Scenario: Inferring a prefix for a root child
- **WHEN** an entry resolves to `/opt` and omits `prefix` and `as`
- **THEN** its active prefix is `opt`
