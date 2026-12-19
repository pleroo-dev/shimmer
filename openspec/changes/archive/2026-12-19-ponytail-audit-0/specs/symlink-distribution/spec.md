# Spec Delta

## MODIFIED Requirements

### Requirement: Profile.d Namespaced Symlinking

Profile links SHALL be named `${padded_seq}--${prefix}--${pkg}--${basename}`, with the sequence zero-padded to the widest active sequence (at least two digits) and the prefix explicit or inferred from the source path. Root-level profile links SHALL omit `${pkg}`. The loader SHALL always be named `shimmer--load-manifest.sh`.

#### Scenario: Linking profile script
- **WHEN** package `foo` under `/work/tools` provides `profile.d/some.lib` and its source has the default sequence and no explicit prefix
- **THEN** `profile.d/50--work-tools--foo--some.lib` is created as a relative symlink

#### Scenario: Linking with an explicit prefix and sequence
- **WHEN** package `foo` provides `profile.d/some.lib` and its source has `sequence=10 prefix=work`
- **THEN** the link is named `profile.d/10--work--foo--some.lib`

#### Scenario: Padding profile link sequences
- **WHEN** active sources use sequences `0`, `10`, and `100`
- **THEN** their profile links start with `000--`, `010--`, and `100--` respectively

#### Scenario: Linking a root-level profile script
- **WHEN** an overlay with `as=dev` and sequence `50` provides `profile.d/env.sh` directly under its root
- **THEN** the link is named `profile.d/50--dev--env.sh`

#### Scenario: Keeping the startup loader name stable
- **WHEN** a configured source provides `profile.d/load-manifest.sh`
- **THEN** the link is named `profile.d/shimmer--load-manifest.sh` regardless of sequence or prefix

### Requirement: Multi-Source Package Traversal and Sequencing

Shimmer SHALL discover active roots in ascending sequence order and give earlier roots canonical precedence subject to existing collision rules. For non-profile categories, an explicit `prefix` or `as` SHALL namespace package links as `${prefix}--${pkg}--${basename}`. An inferred prefix SHALL NOT namespace unique commands. An explicit prefix SHALL NOT by itself rename a root-level command.

#### Scenario: Sequential source traversal
- **WHEN** `sources.list` defines multiple source directories with sequence numbers
- **THEN** package directories are scanned and processed in ascending sequence order

#### Scenario: Source prefix namespacing
- **WHEN** a source entry includes `prefix=work` and a package `foo` provides `bin/tool`
- **THEN** the package link is named `bin/work--foo--tool`

#### Scenario: Preserving a bare name with an inferred prefix
- **WHEN** a source without an explicit prefix provides a unique `bin/tool`
- **THEN** the link is named `bin/tool`

#### Scenario: Preserving a bare name for a root-level overlay command
- **WHEN** a `refactor --as=dev` overlay provides an otherwise unique `bin/tool` directly under its root
- **THEN** the link is named `bin/tool`

### Requirement: Orphaned Symlink Pruning

During apply the CLI SHALL prune managed links that have no candidate at their recorded name and target, including superseded managed names. Ownership SHALL be supported by a configured source or a prior manifest entry for the link. The external-entry preservation requirement remains in force.

#### Scenario: Pruning symlink when source or package is unconfigured
- **WHEN** a managed link points to a package in a source that was removed from `sources.list` or deleted from disk
- **THEN** the stale managed link is removed during apply

#### Scenario: Pruning a superseded link after a sequence or prefix change
- **WHEN** a change to source settings produces a new name for an installed profile script
- **THEN** apply removes the prior managed link and creates the link with the newly generated name
