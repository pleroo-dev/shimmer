# Spec Delta

## MODIFIED Requirements

### Requirement: Mise Toolchain Configuration

The project SHALL define a `.mise.toml` or `mise.toml` configuration pinning
versions for `bats-core`, `shellcheck`, `shfmt`, `markdownlint-cli2`, `getoptions`,
`shdoc`, and `git-cliff`.

#### Scenario: Installing development tools via mise

- **WHEN** a developer executes `mise install` or activates the mise environment
- **THEN** compatible versions of bats, shellcheck, shfmt, markdownlint-cli2,
  getoptions, shdoc, and git-cliff are available in the local PATH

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
