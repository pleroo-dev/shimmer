# Spec Delta

## MODIFIED Requirements

### Requirement: Strict POSIX Option Precedence

Leading positional verbs (`apply`, `cksum`, `remove`, `rm`, `r`, `list`, `ls`, `l`, `dir`) SHALL be parsed as operational modes. Command-line options SHALL support dual flag syntax (`--flag=value`, `--flag value`, and `-f value`), and SHALL precede category arguments. Any remaining positional arguments SHALL be parsed as category names. Unrecognized bare directory paths SHALL be rejected with guidance toward `shimmer dir add`. Option parsing SHALL be pre-generated via getoptions.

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
- **WHEN** `shimmer /path/to/pkgs` is executed
- **THEN** the command halts with a diagnostic error on `stderr` suggesting `shimmer dir add /path/to/pkgs` and exits non-zero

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

### Requirement: Command-Line Help and Usage Information

The `shimmer` script SHALL support `--help` and `-h` options, outputting usage synopsis reflecting modal verbs (`apply`, `cksum`, `remove`, `dir`, `list`), configuration file paths, source attributes, session manifest details, integrity modes, debug profiling options, and examples to standard output, exiting with status 0.

#### Scenario: Displaying help with --help
- **WHEN** `shimmer --help` or `shimmer -h` is executed
- **THEN** complete usage documentation including modal verbs and directory options is printed to standard output and the process exits with status 0

#### Scenario: Displaying help with declarative configuration reference
- **WHEN** `shimmer --help` or `shimmer -h` is executed
- **THEN** complete usage documentation including configuration file paths, syntax, and `dir add` attribute options is printed to standard output

## ADDED Requirements

### Requirement: Multi-Source Package Traversal and Sequencing

Package discovery SHALL iterate over all active source roots configured in `sources.list`, ordered ascending by sequence number. Packages from earlier sequence sources take precedence for canonical link creation, while identical basenames follow collision rules. If a source entry specifies a prefix attribute, created symlinks SHALL be namespaced using `${prefix}--${pkg}--${basename}` format.

#### Scenario: Sequential source traversal
- **WHEN** `sources.list` defines multiple source directories with sequence numbers
- **THEN** package directories are scanned and processed in ascending sequence order

#### Scenario: Source prefix namespacing
- **WHEN** a source entry includes `prefix=work`
- **THEN** symlinks created from that source root are formatted with `${prefix}--${pkg}--${basename}`
