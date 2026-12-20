# Spec Delta

## ADDED Requirements

### Requirement: Profile-Load Filter Operands

In `profile-load` mode, `shimmer` SHALL accept positional `[FILTER...]` operands verbatim without word-splitting, `$PWD` glob expansion, or bare-directory-path rejection.

#### Scenario: Profile-load filter operands preserved verbatim
- **WHEN** `shimmer profile-load 00 '*alias*' 'my file*'` runs in a directory containing matching files
- **THEN** all filter operands are preserved with spaces and literal glob characters intact without expanding against the working directory

#### Scenario: Profile-load accepts path-like filter operands without directory-add rejection
- **WHEN** `shimmer profile-load foo/bar` is executed
- **THEN** `foo/bar` is treated as a profile filter operand rather than rejected with `shimmer dir add` guidance

### Requirement: Profile.d Sequence-Namespaced Symlinking

Profile links SHALL be named `${padded_seq}--${prefix}--${pkg}--${basename}`, with the sequence zero-padded to the widest active sequence (at least two digits) and the prefix explicit or inferred from the source path. Root-level profile links SHALL omit `${pkg}`.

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

### Requirement: Self-Hosting Executable Resolution

When `shimmer` is executed from a `bin` directory (matching `*/bin/shimmer`), `SOURCE_DIR` SHALL resolve to one directory level above (`bin/..`) to target the repository root, enabling self-packaging and self-linking of the `shimmer` executable.

#### Scenario: Invoking shimmer from a bin directory
- **WHEN** the script is executed from `<repo>/bin/shimmer` or a symlink resolving to it
- **THEN** `SOURCE_DIR` resolves to `<repo>` and discovers all sibling packages alongside the root `shimmer` package itself

#### Scenario: Self-linking shimmer executable
- **WHEN** `bin/shimmer` is present in a repository containing packages
- **THEN** a relative symlink named `shimmer` is created under `${TARGET_DIR}/bin/` pointing to the source `bin/shimmer`

## MODIFIED Requirements

### Requirement: Operation Modes (Apply, Cksum, Remove, and List)

The script SHALL support `apply` (default) to create and update symlinks, `cksum` to compile the session manifest, `remove` (`rm`, `r`) to prune managed symlinks, `list` (`ls`, `l`) to output candidate package directories, and `profile-load` to verify the manifest read-only and emit POSIX profile sourcing statements.

#### Scenario: Default apply mode
- **WHEN** `shimmer` is executed without `--mode`
- **THEN** it executes in apply mode, creating managed relative symlinks

#### Scenario: Remove mode pruning
- **WHEN** `shimmer --mode=remove` is executed
- **THEN** it inspects the target category directories and removes only symlinks whose canonical targets resolve inside configured source directories

#### Scenario: Remove mode preserving external entries
- **WHEN** `shimmer --mode=remove` is executed and an external file or symlink exists in target
- **THEN** the external file or external symlink is left unmodified

#### Scenario: Remove mode across multiple configured sources
- **WHEN** `sources.list` contains multiple source roots and `shimmer remove` runs without `--source-dir` or `SHIMMER_SOURCE_DIR`
- **THEN** managed symlinks pointing into any configured source root are removed while external entries remain untouched

#### Scenario: Remove mode scoped to explicit --source-dir
- **WHEN** `sources.list` contains multiple source roots and `shimmer --source-dir=/path/to/one remove` is executed
- **THEN** only symlinks pointing into `/path/to/one` are removed and symlinks from other configured sources remain intact

#### Scenario: Cksum mode manifest compilation
- **WHEN** `shimmer --mode=cksum` is executed
- **THEN** it scans existing targets and publishes `manifest.tsv` in the selected manifest directory without creating or deleting symlinks

#### Scenario: List mode output
- **WHEN** `shimmer list`, `shimmer ls`, or `shimmer l` is executed
- **THEN** candidate package directory names beneath configured source roots are printed to stdout in sorted order, excluding hidden and underscore-prefixed directories

#### Scenario: List mode preserves wildcard category operands without glob expansion
- **WHEN** `shimmer list '*'` runs in a directory containing files
- **THEN** `*` is treated as a literal category name without expanding filenames from the working directory

#### Scenario: Profile-load mode via verb or flag
- **WHEN** `shimmer profile-load` or `shimmer --mode=profile-load` is executed
- **THEN** it runs read-only without acquiring writer locks and emits POSIX sourcing statements for verified profile scripts

### Requirement: Command-Line Help and Usage Information

The `shimmer` script SHALL support `--help` and `-h`, outputting modal verbs (`apply`, `cksum`, `remove`, `dir`, `list`, `profile-load`), configuration paths, source attributes, manifest details, shell startup syntax, integrity modes (`halt`, `skip`, `warn`), debug profiling options, `--version` / `-V`, and examples to stdout, exiting 0.

#### Scenario: Displaying help with --help
- **WHEN** `shimmer --help` or `shimmer -h` is executed
- **THEN** complete usage documentation including modal verbs (including `profile-load`) and directory options is printed to standard output and the process exits with status 0

#### Scenario: Displaying help with declarative configuration reference
- **WHEN** `shimmer --help` or `shimmer -h` is executed
- **THEN** complete usage documentation including configuration file paths, syntax, and `dir add` attribute options is printed to standard output

#### Scenario: Displaying version flag in help output
- **WHEN** `shimmer --help` or `shimmer -h` is executed
- **THEN** the options listing documents `-V, --version`

#### Scenario: Displaying profile-load usage in help output
- **WHEN** `shimmer --help` or `shimmer -h` is executed
- **THEN** help output documents `profile-load [FILTER...]`, `. <(/path/to/shimmer profile-load)`, `eval "$(/path/to/shimmer profile-load)"`, and integrity modes `halt`, `skip`, and `warn` without listing `auto-update` as active

## REMOVED Requirements

### Requirement: Profile.d Namespaced Symlinking
**Reason**: Replaced by `Profile.d Sequence-Namespaced Symlinking`, removing the `shimmer--load-manifest.sh` special-case naming after deleting `profile.d/load-manifest.sh` in `v2`.
**Migration**: Self-hosted installs prune stale `shimmer--load-manifest.sh` symlinks automatically on the next `shimmer apply`.

### Requirement: Self-Hosting Source Directory Resolution
**Reason**: Replaced by `Self-Hosting Executable Resolution`, removing self-linking of `profile.d/load-manifest.sh` in `v2`.
**Migration**: Install or self-host `bin/shimmer` alone and load profiles via `. <(/path/to/shimmer profile-load)` (or `eval "$(/path/to/shimmer profile-load)"`).
