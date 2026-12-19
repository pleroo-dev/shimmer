# Spec Delta

## MODIFIED Requirements

### Requirement: Shfmt Code Formatting

The codebase SHALL provide POSIX `shfmt` formatting and check tasks for the maintained shell sources. Neither task SHALL format or check the generated `bin/shimmer` directly; its consistency SHALL be verified by comparing a fresh build.

#### Scenario: Verifying shell formatting

- **WHEN** the shell formatting check runs
- **THEN** it checks maintained library, loader, and build-script sources without modifying or formatting the standalone bundle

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

### Requirement: Automated GitHub Actions CI Workflow

The repository SHALL define automated CI for pull requests and pushes to `main`, installing its tools via `jdx/mise-action` and a published OpenSpec package, then executing `mise run ci`. CI MUST check the tracked bundle against a fresh build before any verification task that can replace the bundle.

#### Scenario: Running CI on pull request

- **WHEN** a pull request targeting `main` is opened or updated
- **THEN** the workflow installs a usable OpenSpec CLI and runs project verification

#### Scenario: Detecting a stale committed bundle

- **WHEN** the tracked `bin/shimmer` differs from a fresh build
- **THEN** CI reports the drift and fails before any task can mask it by rebuilding in place

### Requirement: Modular Executable Bundling Build Task

The `.mise.toml` `build` task SHALL embed the getoptions parsers and bundle `lib/` modules, including `lib/main.sh`, into the tracked, executable `bin/shimmer`. Identical inputs SHALL produce identical output bytes whether or not `shfmt` is installed.

#### Scenario: Building standalone shimmer executable

- **WHEN** a contributor executes `mise run build`
- **THEN** the result is a self-contained executable with its interpreter header, embedded parsers, and module order intact

#### Scenario: Building with and without the formatter

- **WHEN** the same source files and parser inputs are built with and without `shfmt` available
- **THEN** both builds produce byte-identical executables
