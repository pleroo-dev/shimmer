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

Leading positional verbs SHALL be parsed as operational modes. Command-line options SHALL support dual flag syntax (`--flag=value`, `--flag value`, `-f value`) and precede category arguments. Positional directory arguments and refactor operands SHALL preserve whitespace. Bare directory paths used as category operands SHALL be rejected with guidance toward `shimmer dir add`. Option parsing SHALL be pre-generated via getoptions.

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
- **WHEN** `shimmer refactor` is re-run for an existing overlay with a supplied category that no longer contains a previously included tool
- **THEN** the overlay category directory is cleaned so the removed tool's symlink is pruned and does not linger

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

### Requirement: Profile-Load Filter Operands

In `profile-load` mode, `shimmer` SHALL accept positional `[FILTER...]` operands verbatim without word-splitting, `$PWD` glob expansion, or bare-directory-path rejection.

#### Scenario: Profile-load filter operands preserved verbatim
- **WHEN** `shimmer profile-load 00 '*alias*' 'my file*'` runs in a directory containing matching files
- **THEN** all filter operands are preserved with spaces and literal glob characters intact without expanding against the working directory

#### Scenario: Profile-load accepts path-like filter operands without directory-add rejection
- **WHEN** `shimmer profile-load foo/bar` is executed
- **THEN** `foo/bar` is treated as a profile filter operand rather than rejected with `shimmer dir add` guidance

### Requirement: Process Locking and Concurrency Control

Every mutating operation SHALL hold exclusive writer locks for all targets and persistent resources it changes or reads to compute its changes. Lock identity SHALL follow the canonical resource, not the spelling of the path or an unrelated target or state directory. Locks SHALL be released on normal exit and handled termination. A verified dead owner can be reclaimed only by one contender; an unknown or unproven owner MUST NOT be reclaimed automatically.

#### Scenario: Successful lock acquisition
- **WHEN** a mutating command runs with no conflicting writer
- **THEN** it acquires all required locks before reading mutable state used by the mutation and releases them at completion

#### Scenario: Active lock conflict
- **WHEN** another writer holds a needed lock, including one for the same target reached by a different path spelling
- **THEN** the contender reports the conflict to stderr and exits non-zero without changing protected resources

#### Scenario: Stale lock reclamation
- **WHEN** two contenders try to reclaim the same lock with a verified dead owner
- **THEN** only one can reclaim that generation, with a diagnostic, and neither can remove a successor's live lock

#### Scenario: Owner publication is incomplete
- **WHEN** a contender cannot verify a lock owner
- **THEN** it leaves the lock untouched and reports actionable recovery guidance without proceeding

### Requirement: Target Directory Configuration

The destination SHALL be chosen from the CLI option, then `SHIMMER_TARGET`, `LOCAL_PREFIX`, `TARGET_DIR`, and `${HOME}/.local`, in that order. The CLI SHALL use one absolute, canonical target identity for locking, destination planning, and relative link calculation.

#### Scenario: Default target directory
- **WHEN** no target overrides are set in the environment or options
- **THEN** symlinks are created under `${HOME}/.local`

#### Scenario: Target directory option override
- **WHEN** `--target-dir=/tmp/custom-target` is passed to `shimmer`
- **THEN** symlinks are created under `/tmp/custom-target`

#### Scenario: Relative target directory
- **WHEN** a relative target is supplied and does not yet exist
- **THEN** its links resolve to the intended source files and it shares lock identity with the equivalent absolute target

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

### Requirement: Self-Hosting Executable Resolution

When `shimmer` is executed from a `bin` directory (matching `*/bin/shimmer`), `SOURCE_DIR` SHALL resolve to one directory level above (`bin/..`) to target the repository root, enabling self-packaging and self-linking of the `shimmer` executable.

#### Scenario: Invoking shimmer from a bin directory
- **WHEN** the script is executed from `<repo>/bin/shimmer` or a symlink resolving to it
- **THEN** `SOURCE_DIR` resolves to `<repo>` and discovers all sibling packages alongside the root `shimmer` package itself

#### Scenario: Self-linking shimmer executable
- **WHEN** `bin/shimmer` is present in a repository containing packages
- **THEN** a relative symlink named `shimmer` is created under `${TARGET_DIR}/bin/` pointing to the source `bin/shimmer`

### Requirement: External Target Collision Coexistence

Shimmer MUST preserve external entries, including regular files, directories, and dangling symlinks whose ownership is unknown. For an external collision on a bare binary name, it SHALL use the existing package fallback and warn if that fallback is available. It MUST NOT use a fallback occupied by an external entry.

#### Scenario: Pre-existing external regular file or script
- **WHEN** a regular file exists at `${TARGET_DIR}/bin/shimmer` and the fallback is free
- **THEN** the file is preserved, the incoming source is linked as `shimmer--shimmer`, and stderr identifies the preserved entry and chosen name

#### Scenario: Pre-existing external symlink pointing outside SOURCE_DIR
- **WHEN** `${TARGET_DIR}/bin/tool` points outside all managed sources and the fallback is free
- **THEN** the existing symlink is preserved, the incoming source is linked as `${pkg}--tool`, and a warning is emitted

#### Scenario: Occupied fallback
- **WHEN** the generated fallback path is occupied by an external entry
- **THEN** apply exits non-zero with the conflicting path identified and leaves existing target entries unchanged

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

Apply SHALL prune obsolete symlinks only when ownership is supported by a configured source or an exact link-and-target match in a verified prior manifest bound to the current target. An entry with unknown ownership MUST remain unchanged. Pruning includes superseded managed names and SHALL occur only after the entire link plan has passed preflight.

#### Scenario: Pruning symlink when source or package is unconfigured
- **WHEN** a managed link points into a removed or deleted source and its ownership can still be established
- **THEN** apply removes the stale link

#### Scenario: Pruning a superseded link after a sequence or prefix change
- **WHEN** a managed profile receives a new name after a source setting changes
- **THEN** apply removes the previous link and creates the link with the new name

#### Scenario: Unrelated dangling symlink
- **WHEN** a stale-looking symlink points to a missing file and there is no ownership evidence
- **THEN** apply preserves the dangling symlink

### Requirement: Final Link Plan Preflight

Before pruning or installing links, the CLI SHALL validate every final destination after applying existing naming and fallback rules. It MUST reject conflicting sources that still resolve to the same destination and report that path and both sources. When configured source prefixes can disambiguate the conflict, the diagnostic SHALL mention `prefix=`.

#### Scenario: Equal fallback namespaces across roots
- **WHEN** distinct sources both lead to a final `bin/pkg--tool` destination
- **THEN** apply fails with both source paths named and neither prunes nor installs target links

### Requirement: Explicit Empty Refactor Category

Refactor SHALL reconcile a supplied category even if its directory is empty, applying the normal ownership and collision rules. Categories omitted from the invocation SHALL retain their existing overlay links.

#### Scenario: Emptying an overlay without touching an omitted category
- **WHEN** refactor is given an empty `bin` directory for an installed overlay but no `profile.d` directory
- **THEN** the overlay's owned binary links are pruned and its existing profile links are retained

### Requirement: CLI Version Reporting

The `shimmer` executable SHALL support `--version` and `-V` flags, printing `shimmer <version>` using the deterministically embedded release version to standard output and exiting with status 0 without acquiring locks or modifying target or state directories.

#### Scenario: Displaying bundled version with --version
- **WHEN** `shimmer --version` is executed
- **THEN** it prints `shimmer <version>` matching the embedded `VERSION` value to stdout and exits with status 0 without acquiring locks or altering files

#### Scenario: Displaying bundled version with -V
- **WHEN** `shimmer -V` is executed
- **THEN** it prints `shimmer <version>` matching the embedded `VERSION` value to stdout and exits with status 0 without acquiring locks or altering files
