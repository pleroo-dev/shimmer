# Spec Delta

## ADDED Requirements

### Requirement: CLI Version Reporting

The `shimmer` executable SHALL support `--version` and `-V` flags, printing `shimmer <version>` using the deterministically embedded release version to standard output and exiting with status 0 without acquiring locks or modifying target or state directories.

#### Scenario: Displaying bundled version with --version
- **WHEN** `shimmer --version` is executed
- **THEN** it prints `shimmer <version>` matching the embedded `VERSION` value to stdout and exits with status 0 without acquiring locks or altering files

#### Scenario: Displaying bundled version with -V
- **WHEN** `shimmer -V` is executed
- **THEN** it prints `shimmer <version>` matching the embedded `VERSION` value to stdout and exits with status 0 without acquiring locks or altering files

## MODIFIED Requirements

### Requirement: Command-Line Help and Usage Information

The `shimmer` script SHALL support `--help` and `-h` options, outputting usage synopsis reflecting modal verbs (`apply`, `cksum`, `remove`, `dir`, `list`), configuration file paths, source attributes, session manifest details, integrity modes, debug profiling options, `--version` / `-V`, and examples to standard output, exiting with status 0.

#### Scenario: Displaying help with --help
- **WHEN** `shimmer --help` or `shimmer -h` is executed
- **THEN** complete usage documentation including modal verbs and directory options is printed to standard output and the process exits with status 0

#### Scenario: Displaying help with declarative configuration reference
- **WHEN** `shimmer --help` or `shimmer -h` is executed
- **THEN** complete usage documentation including configuration file paths, syntax, and `dir add` attribute options is printed to standard output

#### Scenario: Displaying version flag in help output
- **WHEN** `shimmer --help` or `shimmer -h` is executed
- **THEN** the options listing documents `-V, --version`
