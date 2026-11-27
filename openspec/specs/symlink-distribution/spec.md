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
- **WHEN** the script is executed by `/bin/sh` or a POSIX-compliant shell environment
- **THEN** the script executes successfully without syntax errors or unbound array errors

### Requirement: Bracketless Condition Testing

All conditional evaluations in the `shimmer` script SHALL use the standard
`test` utility and MUST NOT use bracket syntax (`[` or `[[`).

#### Scenario: Validating directory existence
- **WHEN** the script checks if a source package or target directory exists
- **THEN** the check is performed using `test -d <path>` or `test -e <path>` without bracket tokens

### Requirement: Strict POSIX Option Precedence

Leading positional verbs SHALL be parsed as operational modes. Command-line options SHALL support dual flag syntax (`--flag=value`, `--flag value`, `-f value`) and precede category arguments. Positional directory arguments and refactor operands SHALL preserve whitespace. Bare directory paths containing path separators SHALL be rejected with guidance toward `shimmer dir add`. Option parsing SHALL be pre-generated via getoptions.

#### Scenario: Options preceding category operands
- **WHEN** `shimmer --mode=remove --target-dir=/tmp/target bin profile.d` is executed
- **THEN** `--mode` and `--target-dir` are parsed as options and `bin` and `profile.d` are parsed as categories

#### Scenario: Subcommand mode unification
- **WHEN** invoking either `shimmer remove bin` or `shimmer --mode=remove bin`
- **THEN** the parser assigns `remove` mode and processes `bin` as a category operand

#### Scenario: Mode aliasing and canonicalization
- **WHEN** a mode alias (such as `remove`, `rm`, or `r`) is provided via positional verb or flag
- **THEN** the parser normalizes the alias into its canonical representation (`remove`)

#### Scenario: Dual flag syntax
- **WHEN** flags are passed as either `--target-dir=/tmp/target` or `--target-dir /tmp/target` or `-t /tmp/target`
- **THEN** the parser correctly resolves the target directory value

#### Scenario: Categories following options
- **WHEN** `shimmer bin --mode=remove` is executed
- **THEN** `bin` is parsed as a category and `--mode=remove` is treated as a subsequent category rather than a flag

#### Scenario: Max cksum option parsing
- **WHEN** `shimmer --max-cksum=2097152 bin` is executed
- **THEN** `--max-cksum` is parsed as 2097152 bytes before category processing

#### Scenario: Rejection of bare positional directory arguments
- **WHEN** `shimmer /path/to/pkgs` or `shimmer ./pkgs` is executed
- **THEN** the command halts with a diagnostic error on `stderr` suggesting `shimmer dir add <path>` and exits non-zero

#### Scenario: Mode dir flag with subcommands
- **WHEN** `shimmer --mode=dir add /path/to/pkgs` is executed
- **THEN** the parser assigns `dir` mode and `add` action with the target directory argument

#### Scenario: Preserving directory arguments with spaces
- **WHEN** `shimmer dir add "/path with spaces/pkgs"` is executed
- **THEN** the path is registered with its exact spaces preserved and not split into multiple arguments

#### Scenario: Valid category matching local directory name
- **WHEN** `shimmer share` is executed while a `./share` directory exists in the working directory
- **THEN** `share` is accepted as a category operand rather than being rejected as an unsupported positional directory

#### Scenario: Refactor operand paths containing spaces
- **WHEN** `shimmer refactor --as my-tools --bin "/opt/custom tools/tool1,/opt/custom tools/tool2"` is executed
- **THEN** both `/opt/custom tools/tool1` and `/opt/custom tools/tool2` are ingested with spaces intact into the overlay `bin/` directory

#### Scenario: Clean overlay category recreation
- **WHEN** `shimmer refactor` is re-run for an existing overlay without a previously included tool
- **THEN** the overlay category directory is cleaned so the removed tool's symlink is pruned and does not linger

### Requirement: Operation Modes (Apply, Cksum, Remove, and List)

The script SHALL support `apply` (default) to create and update symlinks, `cksum` to record target signatures and compile session manifest, `remove` (with aliases `rm` and `r`) to prune managed symlinks, and `list` (with aliases `ls` and `l`) to output sorted directory names from which shimmer will process content alongside configured source roots.

#### Scenario: Default apply mode
- **WHEN** `shimmer` is executed without `--mode`
- **THEN** it executes in apply mode, creating managed relative symlinks

#### Scenario: Remove mode pruning
- **WHEN** `shimmer --mode=remove` is executed
- **THEN** it inspects the target category directories and removes only symlinks whose canonical targets resolve inside configured source directories

#### Scenario: Remove mode preserving external entries
- **WHEN** `shimmer --mode=remove` is executed and an external file or symlink exists in target
- **THEN** the external file or external symlink is left unmodified

#### Scenario: Cksum mode manifest compilation
- **WHEN** `shimmer --mode=cksum` is executed
- **THEN** it scans existing targets and compiles `${STATE_DIR}/shimmer/manifest.tsv` without creating or deleting symlinks

#### Scenario: List mode output
- **WHEN** `shimmer list`, `shimmer ls`, or `shimmer l` is executed
- **THEN** candidate package directory names beneath configured source roots are printed to stdout in sorted order, excluding hidden and underscore-prefixed directories

### Requirement: Process Locking and Concurrency Control

The script SHALL acquire an atomic process lock directory in the state directory
before executing any mutation operations (`dir add`, `dir rm`, `refactor`, or
`apply`), storing its process ID in a `pid` file within the lock directory, and
SHALL release the lock upon termination.

#### Scenario: Successful lock acquisition
- **WHEN** `shimmer` executes any mutation command and no other instance is running for `TARGET_DIR`
- **THEN** it atomically creates `${state_dir}/shimmer-<CKSUM>.lock.d` containing a `pid` file with its process ID, where `<CKSUM>` is derived from `cksum` on `TARGET_DIR`

#### Scenario: Active lock conflict
- **WHEN** another active process holds the lock directory for `TARGET_DIR`
- **THEN** the script outputs an error message to `stderr` and exits with a non-zero status

#### Scenario: Stale lock reclamation
- **WHEN** a lock directory exists but the recorded process ID in its `pid` file is no longer running
- **THEN** the script outputs a reclamation notice to `stderr`, safely takes over the lock directory, and proceeds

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
- **WHEN** the source directory contains `foo`, `bar`, `.git`, `.gemini`, and `_`
- **THEN** only `foo` and `bar` are scanned as candidate package directories

### Requirement: Profile.d Namespaced Symlinking

Files located under `profile.d` subdirectories SHALL always be linked using the
namespaced format `${pkg}--${basename}`.

#### Scenario: Linking profile script
- **WHEN** package `foo` provides `profile.d/some.lib`
- **THEN** a relative symlink named `foo--some.lib` is created in `${TARGET_DIR}/profile.d/` pointing to the source file

### Requirement: Binary Linking and Collision Fallback

Files under `bin` SHALL default to being linked as `${basename}` when the
basename is unique across packages, but MUST fall back to `${pkg}--${basename}`
for all instances if duplicate basenames exist across packages. When falling
back due to a duplicate basename, any pre-existing bare `${basename}` link in
the target directory that resolves to any of the colliding sources MUST be
unlinked.

#### Scenario: Unique binary
- **WHEN** package `foo` provides `bin/foo-thang` and no other package provides `bin/foo-thang`
- **THEN** a relative symlink named `foo-thang` is created in `${TARGET_DIR}/bin/` pointing to `foo/bin/foo-thang`

#### Scenario: Colliding binary across packages
- **WHEN** package `bar` provides `bin/bar-thang` and package `zee` provides `bin/bar-thang`
- **THEN** relative symlinks named `bar--bar-thang` and `zee--bar-thang` are created in `${TARGET_DIR}/bin/`

#### Scenario: Removing pre-existing bare link on collision
- **WHEN** a bare link `${TARGET_DIR}/bin/cmd` already exists pointing to `pkgA/bin/cmd` and a new source introduces `pkgB/bin/cmd`
- **THEN** the bare link `${TARGET_DIR}/bin/cmd` is removed and both `pkgA--cmd` and `pkgB--cmd` are created

### Requirement: Post-Loop Collision Warning

When duplicate basenames are detected during linking, the script SHALL emit a
post-loop warning to `stderr` identifying the category, collided file,
contributing packages beneath `SOURCE_DIR`, and fallback link names.

#### Scenario: Warning output on conflict
- **WHEN** both `bar` and `zee` contribute a conflicting binary `bar-thang`
- **THEN** the script outputs a warning message to `stderr` matching the format: `Found multiple bin/bar-thang sources beneath <SOURCE_DIR>(bar zee).` `They have been linked as bar--bar-thang zee--bar-thang.`

### Requirement: Self-Hosting Source Directory Resolution

When `shimmer` is executed from a `bin` directory (matching `*/bin/shimmer`),
`SOURCE_DIR` SHALL resolve to one directory level above (`bin/..`) to target
the repository root, enabling self-packaging and self-linking of both the
`shimmer` executable and the `load-manifest.sh` profile loader.

#### Scenario: Invoking shimmer from a bin directory
- **WHEN** the script is executed from `<repo>/bin/shimmer` or a symlink resolving to it
- **THEN** `SOURCE_DIR` resolves to `<repo>` and discovers all sibling packages alongside the root `shimmer` package itself

#### Scenario: Self-linking shimmer executable
- **WHEN** `bin/shimmer` is present in a repository containing packages
- **THEN** a relative symlink named `shimmer` is created under `${TARGET_DIR}/bin/` pointing to the source `bin/shimmer`

#### Scenario: Self-linking shimmer profile loader
- **WHEN** `profile.d/load-manifest.sh` is present in the repository
- **THEN** a relative symlink named `shimmer--load-manifest.sh` is created under `${TARGET_DIR}/profile.d/` pointing to the source loader script

### Requirement: External Target Collision Coexistence

When an entry already exists at the destination path and does not resolve to a
symlink pointing into `SOURCE_DIR`, `shimmer` SHALL preserve the external entry
unmodified, create the incoming package link with the `${pkg}--${basename}`
fallback name, and emit a collision warning to `stderr`.

#### Scenario: Pre-existing external regular file or script
- **WHEN** a regular file exists at `${TARGET_DIR}/bin/shimmer`
- **THEN** the existing file is preserved unmodified, the package source is linked as `${TARGET_DIR}/bin/shimmer--shimmer`, and a warning is emitted to `stderr` matching: `Found multiple bin/shimmer sources beneath <TARGET_DIR>(external) and` `<SOURCE_DIR>(shimmer). Kept external bin/shimmer; linked source as` `shimmer--shimmer.`

#### Scenario: Pre-existing external symlink pointing outside SOURCE_DIR
- **WHEN** a symlink exists at `${TARGET_DIR}/bin/tool` pointing outside `SOURCE_DIR`
- **THEN** the external symlink is preserved unmodified, the incoming package source is linked as `${pkg}--tool`, and a warning is emitted to `stderr`

### Requirement: Command-Line Help and Usage Information

The `shimmer` script SHALL support `--help` and `-h` options, outputting usage synopsis reflecting modal verbs (`apply`, `cksum`, `remove`, `dir`, `list`), configuration file paths, source attributes, session manifest details, integrity modes, debug profiling options, and examples to standard output, exiting with status 0.

#### Scenario: Displaying help with --help
- **WHEN** `shimmer --help` or `shimmer -h` is executed
- **THEN** complete usage documentation including modal verbs and directory options is printed to standard output and the process exits with status 0

#### Scenario: Displaying help with declarative configuration reference
- **WHEN** `shimmer --help` or `shimmer -h` is executed
- **THEN** complete usage documentation including configuration file paths, syntax, and `dir add` attribute options is printed to standard output

### Requirement: Multi-Source Package Traversal and Sequencing

Package discovery SHALL iterate over all active source roots configured in `sources.list`, ordered ascending by sequence number. Packages from earlier sequence sources take precedence for canonical link creation, while identical basenames follow collision rules. If a source entry specifies a prefix attribute, created symlinks SHALL be namespaced using `${prefix}--${pkg}--${basename}` format.

#### Scenario: Sequential source traversal
- **WHEN** `sources.list` defines multiple source directories with sequence numbers
- **THEN** package directories are scanned and processed in ascending sequence order

#### Scenario: Source prefix namespacing
- **WHEN** a source entry includes `prefix=work`
- **THEN** symlinks created from that source root are formatted with `${prefix}--${pkg}--${basename}`

### Requirement: Orphaned Symlink Pruning

During apply mode, the script SHALL inspect destination category directories and
prune any managed symlink whose canonical target resolves into any configured source
directory but is no longer present in discovered candidate packages.

#### Scenario: Pruning symlink when source or package is unconfigured
- **WHEN** a symlink in the target directory points to a package file inside a source that was removed from `sources.list` or deleted from disk
- **THEN** the symlink is removed during apply mode
