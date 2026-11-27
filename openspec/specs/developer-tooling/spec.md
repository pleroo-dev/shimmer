# Developer Tooling Specification

## Purpose

Establishes a reproducible developer workflow powered by mise, providing
testing with Bats, linting with ShellCheck and markdownlint-cli2, and
formatting with shfmt.

## Requirements

### Requirement: Mise Toolchain Configuration

The project SHALL define a `.mise.toml` or `mise.toml` configuration pinning
versions for `bats-core`, `shellcheck`, `shfmt`, `markdownlint-cli2`, `getoptions`,
and `shdoc`.

#### Scenario: Installing development tools via mise

- **WHEN** a developer executes `mise install` or activates the mise environment
- **THEN** compatible versions of bats, shellcheck, shfmt, markdownlint-cli2,
  getoptions, and shdoc are available in the local PATH

### Requirement: ShellCheck Linting

The codebase SHALL include a task or command to run `shellcheck` across all
shell scripts targeting POSIX compliance.

#### Scenario: Running shellcheck verification

- **WHEN** shellcheck is executed against `bin/shimmer`
- **THEN** it executes in POSIX mode (`-s sh`) with zero warnings or errors

### Requirement: Shfmt Code Formatting

The codebase SHALL include a task or command to run `shfmt` to ensure
consistent POSIX shell formatting.

#### Scenario: Verifying shell formatting

- **WHEN** shfmt is executed in check mode against `bin/shimmer`
- **THEN** it reports zero formatting discrepancies

### Requirement: Bats Unit and Integration Testing

The project SHALL maintain an automated test suite organized into modular
domain-specific Bats files sharing a common helper (`test_helper.bash`) for integration
tests, alongside corresponding unit tests for modular library scripts (`lib/<name>.sh`
paired with `test/unit/lib/<name>.bats`), covering target directory defaults, package discovery,
category selection, namespacing, collision fallback, self-hosting, external file coexistence,
options parsing, modes, and process locking.

#### Scenario: Running test suite

- **WHEN** `bats` is executed against the test directory
- **THEN** all tests execute and pass with zero failures

#### Scenario: Running domain-specific test file

- **WHEN** a contributor executes `bats` against a single modular `.bats` file
- **THEN** only that domain's tests execute and report status independently

#### Scenario: Unit test execution for modular libraries

- **WHEN** executing unit tests for library modules
- **THEN** tests run in isolation with temporary fixtures defined in `setup` and `teardown` routines

### Requirement: API Documentation and Linting with shdoc

The project SHALL maintain structured `shdoc` annotations across public functions and
libraries, verified or generated via automated tasks.

#### Scenario: Generating API documentation

- **WHEN** documentation generation tasks are executed
- **THEN** `shdoc` parses function comments and outputs markdown documentation

### Requirement: Option Parser Generation with getoptions

The project SHALL pre-generate CLI option parsers using `getoptions` into standalone
POSIX shell functions rather than dynamic runtime evaluation.

#### Scenario: Compiling option parser

- **WHEN** option parsing definitions are updated and built
- **THEN** standalone POSIX parsing functions are embedded into the target executable

### Requirement: Documentation and Markdown Linting

The project SHALL maintain markdown documentation across the repository,
including `README.md` and OpenSpec artifacts under `openspec/`, verified by
`markdownlint-cli2`.

#### Scenario: Linting markdown documentation

- **WHEN** markdownlint-cli2 is executed on repository markdown files
- **THEN** it evaluates `README.md` and all markdown files under `openspec/`
  and reports zero lint violations

### Requirement: Composite CI Verification Task

The project configuration SHALL define composite verification tasks in `.mise.toml`:
`ci` for local linting, formatting, Bats testing, and OpenSpec validation; `ci::docker`
for containerized multi-shell matrix validation; and `ci:all` combining static checks
and multi-shell container verification.

#### Scenario: Running local CI verification

- **WHEN** a contributor executes `mise run ci`
- **THEN** all verification checks run sequentially and must all pass for the
  command to succeed

#### Scenario: Running full verification including container matrix

- **WHEN** a contributor executes `mise run ci:all`
- **THEN** `ci` runs followed immediately by `ci::docker`, requiring both to pass

### Requirement: Multi-Shell Container Matrix Verification

The project SHALL provide a containerized multi-shell verification task `ci::docker`
using `alganet/shell-versions:all` and static `mise` to execute Bats tests across POSIX
shells built via `Dockerfile.ci` (symlinked as `Dockerfile`). The task SHALL support
config-driven reference comparison and shell pattern filtering overridable via
environment variables and CLI arguments.

#### Scenario: Running default multi-shell verification

- **WHEN** `mise run ci::docker` is executed
- **THEN** the test container builds and executes Bats across shells matching `SHIMMER_SHELL_MATCH`, comparing TAP outputs against `SHIMMER_SHELL_COMPARE`

#### Scenario: Executing multi-shell matrix via concurrent shards

- **WHEN** `mise run ci::docker` is executed
- **THEN** it executes across 4 concurrent subtask shards (`bash`, `dash`, `ksh`, `yash`) honoring `MISE_JOBS`

#### Scenario: Building container via symlinked Dockerfile

- **WHEN** Docker builds the test image via `Dockerfile` or `Dockerfile.ci`
- **THEN** the image builds successfully with static mise and pre-cached Bats

#### Scenario: Overriding shell matching pattern via CLI argument

- **WHEN** `mise run ci::docker -- --match "bash*"` is executed
- **THEN** only shells matching `bash*` are evaluated against the reference shell

#### Scenario: Overriding reference comparison shell via environment variable

- **WHEN** `SHIMMER_SHELL_COMPARE=/opt/bash_5.3/bin/bash mise run ci::docker` is executed
- **THEN** `/opt/bash_5.3/bin/bash` is used as the reference shell for output comparisons

### Requirement: Runner Environment Profiling

The test infrastructure SHALL include a runner environment profiling script
(`scripts/describe-runner.sh`) executed before test execution. It SHALL output a
standardized profile detailing execution origin (local vs. GitHub Actions), host and
container architectures, CPU emulation status, kernel version, cgroup version, available
CPUs and memory, user ID, umask, workspace mount permissions, and detected shell count.

#### Scenario: Profiling local workstation environment

- **WHEN** `scripts/describe-runner.sh` is executed on a local workstation
- **THEN** it outputs a normalized profile displaying local workstation origin and container runtime details

#### Scenario: Profiling GitHub Actions runner environment

- **WHEN** `scripts/describe-runner.sh` is executed within GitHub Actions
- **THEN** it detects `GITHUB_ACTIONS` and outputs the runner identity alongside system diagnostics

#### Scenario: Emulation detection on architecture mismatch

- **WHEN** container architecture differs from host architecture
- **THEN** the profile explicitly flags active CPU emulation in the diagnostic output

### Requirement: Contributor Workflow Documentation

The repository SHALL include a `CONTRIBUTING.md` document that details local
developer environment setup with mise, the OpenSpec specification-driven
lifecycle, guidance for both AI agents and human contributors, and pull request
acceptance criteria.

#### Scenario: Reviewing contribution guidelines

- **WHEN** a contributor opens `CONTRIBUTING.md`
- **THEN** they find clear instructions for local testing, creating OpenSpec
  change proposals, and meeting CI requirements

### Requirement: Pull Request Template

The repository SHALL maintain a `.github/pull_request_template.md` establishing
a standardized checklist for pull requests, including test passage, lint
compliance, and OpenSpec alignment.

#### Scenario: Opening a pull request

- **WHEN** a contributor creates a new pull request on GitHub
- **THEN** the description is pre-populated with the verification checklist

### Requirement: Automated GitHub Actions CI Workflow

The repository SHALL define an automated CI workflow at
`.github/workflows/ci.yml` that executes on pull requests and pushes to `main`,
installing tools via `jdx/mise-action` and executing `mise run ci`.

#### Scenario: Running CI on pull request

- **WHEN** a pull request targeting `main` is opened or updated
- **THEN** GitHub Actions runs the workflow and verifies all checks pass

### Requirement: Modular Executable Bundling Build Task

The project configuration SHALL define a `build` task in `.mise.toml` that compiles getoptions option parsers and bundles modular library files from `lib/` (including `lib/main.sh`) into the standalone executable `bin/shimmer`.

#### Scenario: Building standalone shimmer executable
- **WHEN** a contributor executes `mise run build`
- **THEN** option parsers are embedded and library modules are concatenated into a standalone executable at `bin/shimmer` with executable permissions
