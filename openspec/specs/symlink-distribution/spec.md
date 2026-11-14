# Symlink Distribution Specification

## Purpose

Discovers modular package directories and safely manages relative symlinks into
target system directories with collision fallback, external file preservation,
process locking, and removal operations.

## Requirements

### Requirement: POSIX Shell Compliance

The `shimmer` script SHALL be fully compliant with POSIX `sh` standards and
MUST NOT use non-standard shell extensions or array declarations.

#### Scenario: Running under standard POSIX shell

- **WHEN** the script is executed by `/bin/sh` or a POSIX-compliant shell
  environment
- **THEN** the script executes successfully without syntax errors or unbound
  array errors

### Requirement: Bracketless Condition Testing

All conditional evaluations in the `shimmer` script SHALL use the standard
`test` utility and MUST NOT use bracket syntax (`[` or `[[`).

#### Scenario: Validating directory existence

- **WHEN** the script checks if a source package or target directory exists
- **THEN** the check is performed using `test -d <path>` or `test -e <path>`
  without bracket tokens

### Requirement: Strict POSIX Option Precedence

Command-line options (`--mode`, `--source-dir`, `--target-dir`, `--state-dir`,
`--max-hash`) SHALL precede positional arguments. Any argument not beginning
with `--` SHALL be interpreted strictly as a category name. Option parsing SHALL
terminate upon encountering the first non-option argument or `--`.

#### Scenario: Options preceding category operands

- **WHEN** `shimmer --mode=remove --target-dir=/tmp/target bin profile.d` is
  executed
- **THEN** `--mode` and `--target-dir` are parsed as options and `bin` and
  `profile.d` are parsed as categories

#### Scenario: Categories following options

- **WHEN** `shimmer bin --mode=remove` is executed
- **THEN** `bin` is parsed as a category and `--mode=remove` is treated as a
  subsequent category rather than a flag

#### Scenario: Max hash option parsing

- **WHEN** `shimmer --max-hash=2097152 bin` is executed
- **THEN** `--max-hash` is parsed as 2097152 bytes before category processing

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
  `${STATE_DIR}/shimmer/manifest.tsv` without creating or deleting symlinks

### Requirement: Process Locking and Concurrency Control

The script SHALL acquire an atomic process lock file in the state directory
before executing operations and SHALL release the lock on termination.

#### Scenario: Successful lock acquisition

- **WHEN** `shimmer` executes and no other instance is running for `TARGET_DIR`
- **THEN** it atomically creates `${state_dir}/shimmer-<HASH>.lock` containing
  its process ID, where `<HASH>` is derived from `cksum` on `TARGET_DIR`

#### Scenario: Active lock conflict

- **WHEN** another active process holds the lock file for `TARGET_DIR`
- **THEN** the script outputs an error message to `stderr` and exits with a
  non-zero status

#### Scenario: Stale lock reclamation

- **WHEN** a lock file exists but the recorded process ID is no longer running
- **THEN** the script outputs a reclamation notice to `stderr`, takes over the
  lock file, and proceeds

### Requirement: Target Directory Configuration

The destination directory SHALL be determined by resolving `SHIMMER_TARGET`,
then `LOCAL_PREFIX`, then `TARGET_DIR`, and defaulting to `${HOME}/.local` if
none are set.

#### Scenario: Default target directory

- **WHEN** no target overrides are set in the environment or options
- **THEN** symlinks are created under `${HOME}/.local`

#### Scenario: Target directory option override

- **WHEN** `--target-dir=/tmp/custom-target` is passed to `shimmer`
- **THEN** symlinks are created under `/tmp/custom-target`

### Requirement: Category Selection Precedence

The set of subdirectories to process SHALL be resolved using a combined
precedence model: command-line positional parameters take first precedence,
followed by `SHIMMER_CATEGORIES`, followed by `SHIMMER_SUBDIRS`, defaulting to
`bin profile.d`.

#### Scenario: Default category traversal

- **WHEN** `shimmer` is invoked with no category arguments and env vars unset
- **THEN** the script processes `bin` and `profile.d`

#### Scenario: Positional category arguments

- **WHEN** `shimmer bin custom` is invoked with category operands
- **THEN** the script processes `bin` and `custom`

### Requirement: Package Directory Discovery

Package directories SHALL be discovered from immediate subdirectories of the
repository source directory, explicitly excluding directories starting with
`.` or `_`.

#### Scenario: Discovering valid packages

- **WHEN** the source directory contains `foo`, `bar`, `.git`, `.gemini`, and
  `_`
- **THEN** only `foo` and `bar` are scanned as candidate package directories

### Requirement: Profile.d Namespaced Symlinking

Files located under `profile.d` subdirectories SHALL always be linked using the
namespaced format `${pkg}--${basename}`.

#### Scenario: Linking profile script

- **WHEN** package `foo` provides `profile.d/some.lib`
- **THEN** a relative symlink named `foo--some.lib` is created in
  `${TARGET_DIR}/profile.d/` pointing to the source file

### Requirement: Binary Linking and Collision Fallback

Files under `bin` SHALL default to being linked as `${basename}` when the
basename is unique across packages, but MUST fall back to `${pkg}--${basename}`
for all instances if duplicate basenames exist across packages.

#### Scenario: Unique binary

- **WHEN** package `foo` provides `bin/foo-thang` and no other package provides
  `bin/foo-thang`
- **THEN** a relative symlink named `foo-thang` is created in
  `${TARGET_DIR}/bin/` pointing to `foo/bin/foo-thang`

#### Scenario: Colliding binary across packages

- **WHEN** package `bar` provides `bin/bar-thang` and package `zee` provides
  `bin/bar-thang`
- **THEN** relative symlinks named `bar--bar-thang` and `zee--bar-thang` are
  created in `${TARGET_DIR}/bin/`

### Requirement: Post-Loop Collision Warning

When duplicate basenames are detected during linking, the script SHALL emit a
post-loop warning to `stderr` identifying the category, collided file,
contributing packages beneath `SOURCE_DIR`, and fallback link names.

#### Scenario: Warning output on conflict

- **WHEN** both `bar` and `zee` contribute a conflicting binary `bar-thang`
- **THEN** the script outputs a warning message to `stderr` matching the format:
  `Found multiple bin/bar-thang sources beneath <SOURCE_DIR>(bar zee).`
  `They have been linked as bar--bar-thang zee--bar-thang.`

### Requirement: Self-Hosting Source Directory Resolution

When `shimmer` is executed from a `bin` directory (matching `*/bin/shimmer`),
`SOURCE_DIR` SHALL resolve to two directory levels above (`bin/../..`) to target
the repository root, enabling self-packaging and self-linking of both the
`shimmer` executable and the `load-manifest.sh` profile loader.

#### Scenario: Invoking shimmer from a bin directory

- **WHEN** the script is executed from `<repo>/shimmer/bin/shimmer` or a symlink
  resolving to it
- **THEN** `SOURCE_DIR` resolves to `<repo>` and discovers all sibling packages
  alongside the `shimmer` package itself

#### Scenario: Self-linking shimmer executable

- **WHEN** `shimmer/bin/shimmer` is present in a repository containing packages
- **THEN** a relative symlink named `shimmer` is created under
  `${TARGET_DIR}/bin/` pointing to the source `shimmer/bin/shimmer`

#### Scenario: Self-linking shimmer profile loader

- **WHEN** `shimmer/profile.d/load-manifest.sh` is present in the repository
- **THEN** a relative symlink named `shimmer--load-manifest.sh` is created under
  `${TARGET_DIR}/profile.d/` pointing to the source loader script

### Requirement: External Target Collision Coexistence

When an entry already exists at the destination path and does not resolve to a
symlink pointing into `SOURCE_DIR`, `shimmer` SHALL preserve the external entry
unmodified, create the incoming package link with the `${pkg}--${basename}`
fallback name, and emit a collision warning to `stderr`.

#### Scenario: Pre-existing external regular file or script

- **WHEN** a regular file exists at `${TARGET_DIR}/bin/shimmer`
- **THEN** the existing file is preserved unmodified, the package source is
  linked as `${TARGET_DIR}/bin/shimmer--shimmer`, and a warning is emitted to
  `stderr` matching:
  `Found multiple bin/shimmer sources beneath <TARGET_DIR>(external) and`
  `<SOURCE_DIR>(shimmer). Kept external bin/shimmer; linked source as`
  `shimmer--shimmer.`

#### Scenario: Pre-existing external symlink pointing outside SOURCE_DIR

- **WHEN** a symlink exists at `${TARGET_DIR}/bin/tool` pointing outside
  `SOURCE_DIR`
- **THEN** the external symlink is preserved unmodified, the incoming package
  source is linked as `${pkg}--tool`, and a warning is emitted to `stderr`

### Requirement: Command-Line Help and Usage Information

The `shimmer` script SHALL support `--help` and `-h` options, outputting usage
synopsis, option descriptions, session manifest details, integrity modes, debug
profiling options, and examples to standard output, and exiting with status 0
without modifying the target directory.

#### Scenario: Displaying help with --help

- **WHEN** `shimmer --help` or `shimmer -h` is executed
- **THEN** complete usage documentation is printed to standard output and the
  process exits with status 0
