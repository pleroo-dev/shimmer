# Spec Delta

## MODIFIED Requirements

### Requirement: Strict POSIX Option Precedence

Leading positional verbs (`apply`, `cksum`, `remove`, `rm`, `r`, `list`, `ls`, `l`, `refactor`) SHALL be parsed
as operational modes. Command-line options SHALL support dual flag syntax (`--flag=value`,
`--flag value`, and `-f value`), and SHALL precede category arguments. Any remaining
positional arguments SHALL be parsed as category names. Option parsing SHALL be
pre-generated via getoptions.

#### Scenario: Options preceding category operands

- **WHEN** `shimmer --mode=remove --target-dir=/tmp/target bin profile.d` is
  executed
- **THEN** `--mode` and `--target-dir` are parsed as options and `bin` and
  `profile.d` are parsed as categories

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
- **THEN** `bin` is parsed as a category and `--mode=remove` is treated as a
  subsequent category rather than a flag

#### Scenario: Max cksum option parsing

- **WHEN** `shimmer --max-cksum=2097152 bin` is executed
- **THEN** `--max-cksum` is parsed as 2097152 bytes before category processing

#### Scenario: Rejection of bare positional directory arguments

- **WHEN** `shimmer /path/to/pkgs` is executed
- **THEN** the command halts with a diagnostic error on `stderr` suggesting `shimmer dir add /path/to/pkgs` and exits non-zero
