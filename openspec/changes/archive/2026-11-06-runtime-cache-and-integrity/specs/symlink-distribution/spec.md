# Spec Delta: symlink-distribution

## MODIFIED Requirements

### Requirement: Operation Modes (Apply and Remove)

The script SHALL support `--mode=apply` (default) to create and update symlinks,
`--mode=remove` to prune managed symlinks, and `--mode=snapshot` to record target
hashes and compile the session manifest without altering symlinks.

#### Scenario: Default apply mode

- **WHEN** `shimmer` is executed without `--mode`
- **THEN** it executes in apply mode, creating managed relative symlinks

#### Scenario: Remove mode pruning

- **WHEN** `shimmer --mode=remove` is executed
- **THEN** it inspects the target category directories and removes only symlinks
  whose canonical targets resolve inside `SOURCE_DIR`

#### Scenario: Remove mode preserving external entries

- **WHEN** `shimmer --mode=remove` is executed and an external file or symlink
  exists in target
- **THEN** the external file or external symlink is left unmodified

#### Scenario: Snapshot mode manifest compilation

- **WHEN** `shimmer --mode=snapshot` is executed
- **THEN** it scans existing targets and compiles
  `${TARGET_DIR}/shimmer/config.rc` without creating or deleting symlinks

## ADDED Requirements

### Requirement: Command-Line Help and Usage Information

The `shimmer` script SHALL support `--help` and `-h` options, outputting usage
synopsis, option descriptions, session manifest details, integrity modes, debug
profiling options, and examples to standard output, and exiting with status 0
without modifying the target directory.

#### Scenario: Displaying help with --help

- **WHEN** `shimmer --help` or `shimmer -h` is executed
- **THEN** complete usage documentation is printed to standard output and the
  process exits with status 0
