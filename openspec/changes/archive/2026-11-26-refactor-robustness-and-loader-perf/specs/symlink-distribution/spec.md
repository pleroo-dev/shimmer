# Spec Delta

## MODIFIED Requirements

### Requirement: Strict POSIX Option Precedence

Leading positional verbs (`apply`, `cksum`, `remove`, `rm`, `r`, `list`, `ls`, `l`, `dir`, `refactor`) SHALL be parsed as operational modes. Command-line options SHALL support dual flag syntax (`--flag=value`, `--flag value`, and `-f value`), and SHALL precede category arguments. Specifying `--mode=dir` SHALL parse following subcommand verbs (`add`, `rm`, `remove`, `list`) equivalently to positional `dir` syntax. Positional directory arguments for `dir add` and `dir rm`, as well as operand lists for `refactor`, SHALL preserve argument boundaries and whitespace. Bare arguments SHALL only be rejected as invalid positional directories if they contain path separators (`/`, `./`, `../`, or `~/`), preserving valid category names that happen to match local working directory folder names. Generating an overlay tree under `refactor` mode SHALL recreate target category directories cleanly to prevent stale symlink accumulation. Option parsing SHALL be pre-generated via getoptions.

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
