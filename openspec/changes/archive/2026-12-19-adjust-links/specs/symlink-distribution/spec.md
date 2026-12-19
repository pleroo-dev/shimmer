# Spec Delta

## MODIFIED Requirements

### Requirement: Profile.d Namespaced Symlinking

Files under `profile.d` SHALL link as `${padded_seq}--${prefix}--${pkg}--${basename}`, with `${padded_seq}` zero-padded to the widest active sequence (minimum 2 digits) and `${prefix}` using the explicit `prefix`/`as` override or `<parent>-<source_basename>` default. Root-level `profile.d` files without a `<pkg>` directory SHALL omit `${pkg}` (`${padded_seq}--${prefix}--${basename}`), and `load-manifest.sh` SHALL always link as `shimmer--load-manifest.sh`.

#### Scenario: Linking profile script
- **WHEN** package `foo` under `/Users/mark/work-tools` (with default `sequence=50` and no explicit `prefix`) provides `profile.d/some.lib`
- **THEN** a relative symlink named `50--mark-work-tools--foo--some.lib` is created in `${TARGET_DIR}/profile.d/` pointing to the source file

#### Scenario: Linking package profile script with explicit sequence and prefix
- **WHEN** package `git` under `/Users/mark/work-tools` configured with `sequence=10` and `prefix=work` provides `profile.d/aliases.sh`
- **THEN** a relative symlink named `10--work--git--aliases.sh` is created in `${TARGET_DIR}/profile.d/`

#### Scenario: Linking profile scripts with dynamic sequence zero-padding
- **WHEN** configured sources define `sequence=0`, `sequence=10`, and `sequence=100`
- **THEN** `profile.d` symlink names in `${TARGET_DIR}/profile.d/` use 3-digit zero-padded sequence prefixes (`000--...`, `010--...`, `100--...`)

#### Scenario: Linking root-level or refactor overlay profile script
- **WHEN** a source root or `refactor --as=iterm-utils` overlay provides `profile.d/iterm2.sh` directly at `<source_root>/profile.d/iterm2.sh` with `sequence=50`
- **THEN** a relative symlink named `50--iterm-utils--iterm2.sh` is created in `${TARGET_DIR}/profile.d/` without repeating the package name

#### Scenario: Exempting load-manifest.sh from sequence and prefix formatting
- **WHEN** `profile.d/load-manifest.sh` is present in a configured source root regardless of `sequence` or `prefix` attributes
- **THEN** a relative symlink named `shimmer--load-manifest.sh` is created in `${TARGET_DIR}/profile.d/`

### Requirement: Multi-Source Package Traversal and Sequencing

Package discovery SHALL scan active `sources.list` roots in ascending `sequence` order, giving earlier sequences canonical precedence while applying collision rules. Default `<parent>-<source_basename>` prefixes SHALL NOT namespace unique non-`profile.d` links; explicit `prefix` or `as` attributes SHALL namespace package links as `${prefix}--${pkg}--${basename}`, while root-level links SHALL use `${basename}`.

#### Scenario: Sequential source traversal
- **WHEN** `sources.list` defines multiple source directories with sequence numbers
- **THEN** package directories are scanned and processed in ascending sequence order

#### Scenario: Source prefix namespacing
- **WHEN** a source entry explicitly includes `prefix=work`
- **THEN** `bin` symlinks created from sub-packages in that source root are formatted as `work--${pkg}--${basename}` and `profile.d` symlinks are formatted as `${padded_seq}--work--${pkg}--${basename}`

#### Scenario: Preserving bare bin symlinks under default source prefix
- **WHEN** a source entry omits `prefix` and `as` (receiving the default `<parent>-<source_basename>` prefix) and provides a unique binary `bin/foo-thang`
- **THEN** a bare relative symlink named `foo-thang` is created in `${TARGET_DIR}/bin/`

#### Scenario: Preserving bare bin symlinks for refactor overlays
- **WHEN** a `refactor --as=copilot` overlay provides a root-level binary named `copilot`
- **THEN** a bare relative symlink named `copilot` is created in `${TARGET_DIR}/bin/`

### Requirement: Orphaned Symlink Pruning

During apply mode, the script SHALL inspect destination category directories and prune any managed symlink whose canonical target resolves into any configured source directory (or previously recorded manifest entry) when either the target file is no longer in discovered candidates or the symlink's filename no longer matches an active generated link name for that target.

#### Scenario: Pruning symlink when source or package is unconfigured
- **WHEN** a symlink in the target directory points to a package file inside a source that was removed from `sources.list` or deleted from disk
- **THEN** the symlink is removed during apply mode

#### Scenario: Pruning superseded symlink name on sequence or prefix change
- **WHEN** an existing managed symlink `profile.d/foo--some.lib` or `profile.d/10--work--foo--some.lib` points to a valid candidate script whose updated configuration now generates `profile.d/80--work--foo--some.lib`
- **THEN** apply mode removes the superseded symlink and leaves only `profile.d/80--work--foo--some.lib`
