# Spec Delta

## MODIFIED Requirements

### Requirement: Mise Toolchain Configuration

The project SHALL define a `.mise.toml` or `mise.toml` configuration pinning
versions for `bats-core`, `shellcheck`, `shfmt`, `markdownlint-cli2`, `getoptions`,
`git-cliff`, and `yamllint`.

#### Scenario: Installing development tools via mise

- **WHEN** a developer executes `mise install` or activates the mise environment
- **THEN** compatible versions of bats, shellcheck, shfmt, markdownlint-cli2,
  getoptions, git-cliff, and yamllint are available in the local PATH

### Requirement: Multi-Shell Container Matrix Verification

The project SHALL provide `ci::docker` using `alganet/shell-versions:all` and static `mise` with pre-cached `bats` (and `MISE_AUTO_INSTALL=0`) to execute Bats against POSIX shells. `Dockerfile` SHALL point to the tracked `dockerfile.ci` with matching case. The matrix SHALL support the existing environment overrides and CLI shell filter.

#### Scenario: Running default multi-shell verification

- **WHEN** `mise run ci::docker` is executed
- **THEN** the container builds and the matrix runs Bats using `SHIMMER_SHELL_MATCH` and `SHIMMER_SHELL_COMPARE` when set

#### Scenario: Executing multi-shell matrix via concurrent shards

- **WHEN** the default matrix runs without a custom filter
- **THEN** its Bash, Dash, Ksh, and Yash shards honor `MISE_JOBS`

#### Scenario: Building container via symlinked Dockerfile

- **WHEN** Docker builds via `Dockerfile` or `dockerfile.ci` on a case-sensitive checkout
- **THEN** it resolves the same definition with static mise and pre-cached Bats

#### Scenario: Overriding shell matching pattern via CLI argument

- **WHEN** `mise run ci::docker -- --match "bash*"` is executed
- **THEN** only matching Bash shells are evaluated against the reference shell

#### Scenario: Overriding reference comparison shell via environment variable

- **WHEN** `SHIMMER_SHELL_COMPARE=/opt/bash_5.3/bin/bash mise run ci::docker` is executed
- **THEN** the matrix uses that Bash as its reference

## REMOVED Requirements

### Requirement: API Documentation and Linting with shdoc

**Reason**: The vendored `scripts/shdoc` binary is unused and has no `mise` task or CI wiring; user-facing documentation lives in `README.md` and `docs/index.html`.
**Migration**: Remove `scripts/shdoc`; keep structured `@description` comments in `lib/*.sh` as lightweight inline documentation.
