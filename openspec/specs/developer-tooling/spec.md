# Developer Tooling Specification

## Purpose

Establishes a reproducible developer workflow powered by mise, providing
testing with Bats, linting with ShellCheck and markdownlint-cli2, and
formatting with shfmt.

## Requirements

### Requirement: Mise Toolchain Configuration

The project SHALL define a `.mise.toml` or `mise.toml` configuration pinning
versions for `bats-core`, `shellcheck`, `shfmt`, `markdownlint-cli2`, `getoptions`,
`shdoc`, and `git-cliff`.

#### Scenario: Installing development tools via mise

- **WHEN** a developer executes `mise install` or activates the mise environment
- **THEN** compatible versions of bats, shellcheck, shfmt, markdownlint-cli2,
  getoptions, shdoc, and git-cliff are available in the local PATH

### Requirement: ShellCheck Linting

The codebase SHALL include a task or command to run `shellcheck` across all
shell scripts targeting POSIX compliance.

#### Scenario: Running shellcheck verification

- **WHEN** shellcheck is executed against `bin/shimmer`
- **THEN** it executes in POSIX mode (`-s sh`) with zero warnings or errors

### Requirement: Shfmt Code Formatting

The codebase SHALL provide POSIX `shfmt` formatting and check tasks for the maintained shell sources. Neither task SHALL format or check the generated `bin/shimmer` directly; its consistency SHALL be verified by comparing a fresh build.

#### Scenario: Verifying shell formatting

- **WHEN** the shell formatting check runs
- **THEN** it checks maintained library, loader, and build-script sources without modifying or formatting the standalone bundle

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
including `README.md`, `CONTRIBUTING.md`, `CHANGELOG.md`, and OpenSpec artifacts
under `openspec/`, verified by `markdownlint-cli2`.

#### Scenario: Linting markdown documentation

- **WHEN** markdownlint-cli2 is executed on repository markdown files
- **THEN** it evaluates `README.md` and all markdown files under `openspec/`
  and reports zero lint violations

#### Scenario: Linting generated changelog markdown

- **WHEN** `mise run lint:md` is executed after updating `CHANGELOG.md`
- **THEN** `markdownlint-cli2` validates `CHANGELOG.md` and reports zero lint violations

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

The project SHALL provide `ci::docker` using `alganet/shell-versions:all` and static `mise` to execute Bats against POSIX shells. `Dockerfile` SHALL point to the tracked `Dockerfile.ci` with matching case. The matrix SHALL support the existing environment overrides and CLI shell filter.

#### Scenario: Running default multi-shell verification

- **WHEN** `mise run ci::docker` is executed
- **THEN** the container builds and the matrix runs Bats using `SHIMMER_SHELL_MATCH` and `SHIMMER_SHELL_COMPARE` when set

#### Scenario: Executing multi-shell matrix via concurrent shards

- **WHEN** the default matrix runs without a custom filter
- **THEN** its Bash, Dash, Ksh, and Yash shards honor `MISE_JOBS`

#### Scenario: Building container via symlinked Dockerfile

- **WHEN** Docker builds via `Dockerfile` or `Dockerfile.ci` on a case-sensitive checkout
- **THEN** it resolves the same definition with static mise and pre-cached Bats

#### Scenario: Overriding shell matching pattern via CLI argument

- **WHEN** `mise run ci::docker -- --match "bash*"` is executed
- **THEN** only matching Bash shells are evaluated against the reference shell

#### Scenario: Overriding reference comparison shell via environment variable

- **WHEN** `SHIMMER_SHELL_COMPARE=/opt/bash_5.3/bin/bash mise run ci::docker` is executed
- **THEN** the matrix uses that Bash as its reference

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

The repository SHALL define automated CI for pull requests and pushes to `main`, installing its tools via `jdx/mise-action` and a published OpenSpec package, then executing `mise run ci`. CI MUST check the tracked bundle against a fresh build before any verification task that can replace the bundle, and validate Conventional Commit PR titles targeting `main`.

#### Scenario: Running CI on pull request

- **WHEN** a pull request targeting `main` is opened or updated
- **THEN** the workflow installs a usable OpenSpec CLI and runs project verification

#### Scenario: Detecting a stale committed bundle

- **WHEN** the tracked `bin/shimmer` differs from a fresh build
- **THEN** CI reports the drift and fails before any task can mask it by rebuilding in place

#### Scenario: Validating Conventional Commit PR titles

- **WHEN** a pull request targeting `main` is opened, edited, or synchronized
- **THEN** CI checks that the PR title follows Conventional Commits syntax and fails non-conforming titles

### Requirement: Modular Executable Bundling Build Task

The `.mise.toml` `build` task SHALL embed the getoptions parsers, the tracked release version from `VERSION`, and `lib/` modules (including `lib/main.sh`) into the tracked, executable `bin/shimmer`. Identical inputs SHALL produce identical output bytes whether or not `shfmt` is installed.

#### Scenario: Building standalone shimmer executable

- **WHEN** a contributor executes `mise run build`
- **THEN** the result is a self-contained executable with its interpreter header, embedded parsers, and module order intact

#### Scenario: Building with and without the formatter

- **WHEN** the same source files and parser inputs are built with and without `shfmt` available
- **THEN** both builds produce byte-identical executables

#### Scenario: Embedding tracked release version deterministically

- **WHEN** `scripts/build.sh` runs with a valid tracked `VERSION` file
- **THEN** `bin/shimmer` embeds `SHIMMER_VERSION` from `VERSION` deterministically regardless of git state, and fails non-zero if `VERSION` is missing or malformed
