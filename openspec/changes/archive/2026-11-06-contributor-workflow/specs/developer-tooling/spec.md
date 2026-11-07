# Spec Delta: developer-tooling

## ADDED Requirements

### Requirement: Composite CI Verification Task

The project configuration SHALL define a composite `ci` task in `.mise.toml`
that runs ShellCheck linting, shfmt format verification, markdown linting, the
Bats test suite, and strict OpenSpec validation.

#### Scenario: Running local CI verification

- **WHEN** a contributor executes `mise run ci`
- **THEN** all verification checks run sequentially and must all pass for the
  command to succeed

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
