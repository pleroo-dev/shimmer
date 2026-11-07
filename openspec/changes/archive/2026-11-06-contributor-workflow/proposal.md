# Proposal: Contributor Workflow and CI Process

## Why

As `shimmer` evolves into an active open-source project, contributors and AI
agents need clear, predictable guidance on local development practices,
OpenSpec workflow expectations, and automated pull request verification.
Establishing a `CONTRIBUTING.md`, a pull request template, a composite local CI
task, and an automated GitHub Actions CI workflow provides transparent quality
gates without blocking contributors unfamiliar with OpenSpec.

## What Changes

- Add `CONTRIBUTING.md` outlining the `mise` environment, OpenSpec-driven
  philosophy, contribution pathways for both AI agents and human developers, and
  pull request criteria.
- Add `.github/pull_request_template.md` providing a standard pull request
  checklist that includes test execution, linting, and OpenSpec alignment.
- Add `.github/workflows/ci.yml` to run the full verification suite
  automatically on pull requests targeting `main`.
- Add a composite `ci` task in `.mise.toml` that runs `lint`, `lint:fmt`,
  `lint:md`, `test`, and `openspec validate --specs --strict`.

## Capabilities

### New Capabilities

No new capabilities are introduced in this change.

### Modified Capabilities

- `developer-tooling`: Adds requirements for composite CI verification tasks and
  contributor documentation.

## Impact

- Adds `CONTRIBUTING.md`, `.github/pull_request_template.md`, and
  `.github/workflows/ci.yml`.
- Updates `.mise.toml` with the `ci` composite task.
- Extends the `developer-tooling` specification.
