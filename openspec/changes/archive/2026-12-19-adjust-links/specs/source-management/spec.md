# Spec Delta

## MODIFIED Requirements

### Requirement: Persistent Sources Configuration File

Configured source roots SHALL resolve from `${XDG_CONFIG_HOME:-${HOME}/.config}/shimmer/sources.list`, falling back to `${STATE_DIR}/shimmer/sources.list`, ignoring comments and blank lines under `[sources]` and `[aliases]`. Entries SHALL support `path=<path>` (`~` expanded to `${HOME}`), `sequence=<int>` (default `50`), and `prefix=<string>` (`as=`), defaulting omitted prefixes to `<parent>-<source_basename>` (`<source_basename>` at `/`).

#### Scenario: Reading configured sources
- **WHEN** `sources.list` contains multiple realpath entries
- **THEN** each non-empty entry is processed as an active package source root directory

#### Scenario: Handling blank lines or whitespace
- **WHEN** `sources.list` contains blank lines or trailing whitespace
- **THEN** blank lines and trailing whitespace are ignored during source resolution

#### Scenario: Reading declarative sources configuration
- **WHEN** `${XDG_CONFIG_HOME}/shimmer/sources.list` contains a `[sources]` section
- **THEN** each entry is parsed for `path`, optional `sequence`, and optional `prefix` (or `as`) attributes

#### Scenario: Fallback to legacy state sources list
- **WHEN** `${XDG_CONFIG_HOME}/shimmer/sources.list` is missing and `${STATE_DIR}/shimmer/sources.list` exists
- **THEN** entries are read as newline-delimited paths with default `sequence=50` and default `<parent>-<source_basename>` prefix

#### Scenario: Handling tilde expansion in paths
- **WHEN** a source path entry starts with `~/`
- **THEN** `~` is expanded to `${HOME}` before resolving directory realpaths

#### Scenario: Defaulting omitted prefix to parent and source basename
- **WHEN** a source entry for `/Users/mark/work-tools` omits `prefix` and `as`
- **THEN** its active prefix resolves to `mark-work-tools`

#### Scenario: Defaulting omitted prefix for root-child directory
- **WHEN** a source entry for `/opt` omits `prefix` and `as`
- **THEN** its active prefix resolves to `opt` because its parent directory is `/`
