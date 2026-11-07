# Design: Contributor Workflow and CI Architecture

## Context

See `proposal.md` for background and motivation. The project requires welcoming
guidelines for external contributors, instructions for AI coding assistants,
local parity with CI via `mise`, and automated verification on GitHub pull
requests.

## Goals / Non-Goals

**Goals:**

- Provide a comprehensive `CONTRIBUTING.md` documenting both AI-assisted
  workflows and manual human contributions.
- Standardize pull request reviews via `.github/pull_request_template.md`.
- Provide complete local parity with remote CI through a `mise run ci` composite
  task.
- Establish an automated GitHub Actions workflow (`.github/workflows/ci.yml`)
  verifying linting, formatting, test suite passage, and OpenSpec compliance.

**Non-Goals:**

- Enforcing blocking local git pre-commit hooks that would impede contributors
  unfamiliar with OpenSpec.
- Auto-merging pull requests without maintainer review.

## Decisions

### Decision 1: Two-Track Contribution Pathways in CONTRIBUTING.md

`CONTRIBUTING.md` establishes two explicit paths to welcome all contributors:

- **Track A (AI Agents / OpenSpec-First)**: Contributors utilizing AI CLI tools
  (Gemini CLI, Claude, Cursor) are guided to follow the OpenSpec lifecycle
  (`/opsx:propose`, `/opsx:apply`, `/opsx:archive`).
- **Track B (Human Developers / Code-First)**: Contributors unfamiliar with
  OpenSpec are invited to write code and tests directly; maintainers assist with
  formalizing specifications during PR review.

*Alternative considered:* Requiring all PRs to be created exclusively via
OpenSpec tooling before acceptance. *Rejected:* Adds unnecessary friction for
first-time open-source contributors.

### Decision 2: Composite Local CI Task via mise

A composite task `[tasks.ci]` is added to `.mise.toml`:

```toml
[tasks.ci]
description = "Run full continuous integration verification suite"
depends = ["lint", "lint:fmt", "lint:md", "test"]
run = "openspec validate --specs --strict"
```

This guarantees developers can run one command locally (`mise run ci`) and get
the exact same verification results as GitHub Actions.

### Decision 3: GitHub Actions CI via jdx/mise-action

The GitHub Actions workflow (`.github/workflows/ci.yml`) triggers on pull
requests targeting `main` and pushes to `main`. It uses `jdx/mise-action` to
install tools defined in `.mise.toml`, then executes `mise run ci`.

## Risks / Trade-offs

- **Markdownlint violations in new documentation:** New markdown documents
  (`CONTRIBUTING.md`, PR template) could fail lint checks.
  → *Mitigation:* Enforce line wrapping at 80 characters, heading blank lines,
  and verify with `mise run lint:md`.
- **OpenSpec CLI availability in CI:** The GitHub Actions runner requires
  `openspec` to be installed or available to run `openspec validate`.
  → *Mitigation:* Ensure `openspec` or `@openspec/cli` is provisioned in the CI
  workflow runner environment.
