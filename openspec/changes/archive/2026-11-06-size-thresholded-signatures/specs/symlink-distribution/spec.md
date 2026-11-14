# Spec Delta: symlink-distribution

## MODIFIED Requirements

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
