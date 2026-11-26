# Shell Standards Specification

## Purpose

Defines opinionated architectural, syntactic, CLI, and operational requirements for robust, maintainable, and testable shell scripts across POSIX sh and Bash.

## Requirements

### Requirement: Variable syntax and quoting

All variable references SHALL use explicit curly braces and quotation marks unless unquoted word-splitting or globbing is deliberately required and documented.

#### Scenario: Variable expansion in commands

- **WHEN** a variable is expanded in arguments or expressions
- **THEN** the syntax SHALL be `"${VARIABLE}"`

#### Scenario: Configuration assignment defaults

- **WHEN** declaring module-level constants or finalized configuration values with defaults
- **THEN** variables SHALL use the `readonly KEY="${KEY:=DEFAULT}"` pattern, while option-parsed CLI options use mutable staging variables prior to finalization

### Requirement: Predicates and conditionals

Conditional checks SHALL favor explicit `test` commands over single brackets, and SHALL favor flat `case` statements over deeply nested `if/elif` blocks.

#### Scenario: Condition testing

- **WHEN** testing string or file conditions in an if-statement
- **THEN** `if test ...; then` SHALL be used instead of `if [ ... ]; then`

#### Scenario: Case pattern matching

- **WHEN** matching patterns in `case` statements
- **THEN** branches SHALL use balanced leading and trailing parentheses `(pattern1|pattern2)`

### Requirement: Function returns and error discipline

Functions SHALL leverage integer return codes for status signaling and SHALL NOT call `exit` directly in library functions or helpers.

#### Scenario: Helper function failure

- **WHEN** a non-fatal or domain error occurs inside a library function
- **THEN** the function SHALL return a non-zero exit status (`return 1`..`255`) and leave process exit handling to `main`

#### Scenario: Predicate query functions

- **WHEN** an inspection or query function (`is_*`, `has_*`) is called
- **THEN** it SHALL emit no stdout and return 0 for true or 1 for false

### Requirement: Modularization and namespacing

Library files SHALL be compartmentalized into topical modules using pseudo-namespacing separated by double underscores.

#### Scenario: Function naming in modules

- **WHEN** a public or private function is defined in a topical module
- **THEN** public functions SHALL follow `<namespace>__<action>` and private helpers SHALL follow `_<namespace>__<action>`

#### Scenario: Module initialization

- **WHEN** a library module requires setup or dependency verification
- **THEN** it SHALL defer execution to an explicit `<namespace>__init()` function and remain side-effect-free upon sourcing

### Requirement: Command-line argument and mode parsing

Executables SHALL support dual flag syntax for options, short flags, and unified subcommands and modes into a single dispatch variable.

#### Scenario: Flag argument parsing

- **WHEN** a flag option is provided on the command line
- **THEN** the parser SHALL accept both `--flag=value` and `--flag value`, as well as `-f=value` and `-f value`

#### Scenario: Subcommand and mode unification

- **WHEN** invoking either `cmd subcommand [args]` or `cmd --mode=subcommand [args]`
- **THEN** the parser SHALL assign the target mode to `CMD__MODE` and route to the identical execution path

#### Scenario: Mode aliasing and canonicalization

- **WHEN** a mode or subcommand alias (such as `remove`, `rm`, `r`, or `rename`, `re`, `R`) is provided via flag or positional argument
- **THEN** the parser SHALL normalize the alias into its canonical representation (`remove` or `rename`) before assigning to `CMD__MODE`

#### Scenario: Deterministic flag-to-variable transformation

- **WHEN** mapping command-line flags and configuration keys to internal variables or environment keys
- **THEN** kebab-case flag names SHALL deterministically transform to snake_case for local variables (`--max-count` -> `max_count`) and SCREAMING_SNAKE_CASE with namespace prefix for global/environment variables (`--max-count` -> `CMD__MAX_COUNT` or `NAMESPACE_MAX_COUNT`)

#### Scenario: Pre-generated option parsing with getoptions

- **WHEN** building CLI option parsers for executable tools
- **THEN** option parsers SHALL be pre-generated into standalone POSIX functions using getoptions (via `gengetoptions embed` or external compilation) rather than evaluating getoptions dynamically at runtime

### Requirement: Output stream and logging discipline

Executables and libraries SHALL enforce strict separation between pure data on standard output and diagnostics on standard error.

#### Scenario: Diagnostic logging format

- **WHEN** an internal diagnostic or debug log message is emitted by any module
- **THEN** it SHALL be written to standard error with ISO-8601 timestamp, log level, file, function, line number, and message text, without altering plain-text user-facing CLI warnings, errors, or interactive prompts

#### Scenario: Dynamic file resolution

- **WHEN** identifying the executing source file in logs or diagnostics
- **THEN** the file identity SHALL be resolved dynamically rather than hard-coded into the file content

### Requirement: File system and state separation

Instance-specific files SHALL strictly conform to the XDG Base Directory specification and maintain total separation between configuration and machine state.

#### Scenario: Config and state directory resolution

- **WHEN** reading or writing persistent application files
- **THEN** configuration SHALL live under `${XDG_CONFIG_HOME}` and machine state, logs, and locks SHALL live under `${XDG_STATE_HOME}` with zero state written to config

### Requirement: Code formatting with shfmt

All shell scripts SHALL be formatted with shfmt and validated via formatting check quality gates in continuous integration.

#### Scenario: Code formatting enforcement

- **WHEN** validating script formatting
- **THEN** all executable and library scripts SHALL comply with `shfmt -d` without diffs

### Requirement: Static analysis with ShellCheck

All shell scripts SHALL pass ShellCheck linting without unhandled warnings, and any necessary suppression SHALL carry an explicit directive and rationale.

#### Scenario: Static linting execution

- **WHEN** running static analysis across the repository
- **THEN** ShellCheck SHALL execute with no warnings on production scripts, and any justified suppression SHALL use `# shellcheck disable=SC####` with an inline explanation

### Requirement: API documentation with shdoc

Public functions and library modules SHALL declare structured shdoc annotations to enable automated documentation generation.

#### Scenario: Function documentation annotations

- **WHEN** a public module function is declared in a library
- **THEN** it SHALL include `@description`, `@arg`, and `@return` shdoc docstring comments parsable by shdoc

### Requirement: Automated testing structure with Bats-core

Automated behavioral and unit testing SHALL use Bats-core as the standard test framework (rejecting dormant alternatives like shunit2), maintaining a 1:1 file coupling with tested scripts.

#### Scenario: Unit and integration test discovery

- **WHEN** inspecting the test suite
- **THEN** modular library files (`lib/<name>.sh`) SHALL have corresponding unit test files (`test/unit/lib/<name>.bats`), and CLI executables SHALL have corresponding behavioral integration test files (`test/*.bats` or `test/integration/*.bats`)

#### Scenario: Test isolation and fixtures

- **WHEN** executing a Bats test file
- **THEN** test fixtures SHALL use `setup` and `teardown` routines with isolated temporary directories to prevent state leakage
