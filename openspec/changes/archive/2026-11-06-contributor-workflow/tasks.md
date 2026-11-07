# Tasks: Contributor Workflow and CI Process

## 1. Local Tooling & Composite CI Task

- [x] 1.1 Add the `ci` composite task to `.mise.toml` depending on `lint`,
  `lint:fmt`, `lint:md`, and `test`, and running
  `openspec validate --specs --strict`.
- [x] 1.2 Verify `mise run ci` executes locally and passes all checks.

## 2. Contributor Guidelines Documentation

- [x] 2.1 Create `CONTRIBUTING.md` documenting developer environment setup,
  OpenSpec-driven lifecycle, AI agent and human contribution tracks, and pull
  request criteria.
- [x] 2.2 Run `markdownlint-cli2 "CONTRIBUTING.md"` to verify formatting
  compliance.

## 3. Pull Request Template & GitHub Actions Workflow

- [x] 3.1 Create `.github/pull_request_template.md` providing a standardized
  pull request checklist.
- [x] 3.2 Create `.github/workflows/ci.yml` defining automated CI on pull
  requests using `jdx/mise-action` to run `mise run ci`.

## 4. End-to-End Quality Verification

- [x] 4.1 Run `mise run ci` to verify that linting, formatting, tests, and
  OpenSpec specs validation execute cleanly in a single pass.
- [x] 4.2 Run `markdownlint-cli2` across all documentation and OpenSpec
  artifacts to verify zero markdown issues.
