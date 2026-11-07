# Spec Delta: developer-tooling

## Purpose

Establishes a reproducible developer workflow powered by mise, providing
testing with Bats, linting with ShellCheck and markdownlint-cli2, and
formatting with shfmt.

## ADDED Requirements

### Requirement: Mise Toolchain Configuration

The project SHALL define a `.mise.toml` or `mise.toml` configuration pinning
versions for `bats-core`, `shellcheck`, `shfmt`, and `markdownlint-cli2`.

#### Scenario: Installing development tools via mise

- **WHEN** a developer executes `mise install` or activates the mise environment
- **THEN** compatible versions of bats, shellcheck, shfmt, and
  markdownlint-cli2 are available in the local PATH

### Requirement: ShellCheck Linting

The codebase SHALL include a task or command to run `shellcheck` across all
shell scripts targeting POSIX compliance.

#### Scenario: Running shellcheck verification

- **WHEN** shellcheck is executed against `shimmer/bin/shimmer`
- **THEN** it executes in POSIX mode (`-s sh`) with zero warnings or errors

### Requirement: Shfmt Code Formatting

The codebase SHALL include a task or command to run `shfmt` to ensure
consistent POSIX shell formatting.

#### Scenario: Verifying shell formatting

- **WHEN** shfmt is executed in check mode against `shimmer/bin/shimmer`
- **THEN** it reports zero formatting discrepancies

### Requirement: Bats Unit and Integration Testing

The project SHALL include automated tests using Bats covering default
behavior, target directory overrides, package discovery, category selection,
and collision fallback.

#### Scenario: Running test suite

- **WHEN** `bats` is executed against the test directory
- **THEN** all tests execute and pass with zero failures

### Requirement: Documentation and Markdown Linting

The project SHALL maintain markdown documentation across the repository,
including `README.md` and OpenSpec artifacts under `openspec/`, verified by
`markdownlint-cli2`.

#### Scenario: Linting markdown documentation

- **WHEN** markdownlint-cli2 is executed on repository markdown files
- **THEN** it evaluates `README.md` and all markdown files under `openspec/`
  and reports zero lint violations
