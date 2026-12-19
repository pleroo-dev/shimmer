# Contributing to Shimmer

Thank you for contributing to `shimmer`! Whether you are fixing a bug, adding
features, improving documentation, or refining specifications, your help is
welcome.

This project is specification-driven, powered by
[OpenSpec](https://openspec.dev) and managed locally via
[mise](https://mise.jdx.dev/).

## Development Environment Setup

All developer tooling is pinned and managed automatically by `mise`:

- **`bats-core`**: Automated unit and integration testing.
- **`shellcheck`**: Shell script static analysis for POSIX compliance.
- **`shfmt`**: POSIX shell formatting.
- **`markdownlint-cli2`**: Markdown documentation linting.

### Installing Tools

Install the development environment with a single command:

```sh
mise install
```

### Running Verification Locally

You can run the full continuous integration suite locally:

```sh
mise run ci
```

For comprehensive multi-shell testing inside Docker across real POSIX shells (bash, dash, ksh, mksh, yash):

```sh
mise run ci:all        # Runs local CI checks followed by container matrix
mise run ci::docker    # Runs container matrix across 4 concurrent shards
```

Individual tasks can also be run independently:

```sh
mise run test       # Run Bats test suite
mise run lint       # Run ShellCheck across bin/shimmer, lib/*.sh, scripts/*.sh
mise run lint:fmt   # Check POSIX shell formatting
mise run fmt        # Apply POSIX shell formatting
mise run lint:md    # Lint markdown documentation and specs
```

After editing shell modules, run `mise run fmt` and `mise run build`, then
include the regenerated `bin/shimmer` with your changes. CI compares it with
a fresh build without rewriting it.

## The OpenSpec-Driven Philosophy

`shimmer` uses OpenSpec to keep system behavior predictable and thoroughly
documented:

- **Canonical Specs (`openspec/specs/`)**: Define what the system must do as a
  durable, living contract.
- **Changes (`openspec/changes/`)**: Proposed modifications are planned as
  discrete changes with verifiable requirements and scenarios before or during
  implementation.

## Contribution Pathways

We welcome both AI-assisted and human-driven contributions. Choose the path that
best matches your workflow:

### Track A: AI-Assisted Development (OpenSpec First)

If you are using AI CLI assistants (such as Gemini CLI, Claude Code, or Cursor):

1. **Explore & Plan**: Use `/opsx:explore` to explore ideas, or `/opsx:propose`
   to scaffold a new change.
2. **Implement**: Use `/opsx:apply` to work through the generated task checklist
   and automated tests.
3. **Verify & Sync**: Verify with `mise run ci`, sync specs, and archive using
   `/opsx:archive`.

### Track B: Human Contributors (Code First)

You do **not** need prior OpenSpec experience to contribute code or fixes:

1. Create a branch and implement your code changes in `lib/` or `bin/shimmer`.
2. Add automated unit or integration tests in `test/`.
3. Verify your changes pass `mise run ci` (and optionally `mise run ci::docker` if Docker is available).
4. Submit a Pull Request. Maintainers will gladly assist with drafting or
   updating the corresponding OpenSpec specification during review.

## Pull Request Guidelines

Before submitting your pull request, ensure:

- All Bats tests pass (`mise run test`).
- Code passes ShellCheck without warnings (`mise run lint`).
- Code adheres to POSIX formatting standards (`mise run lint:fmt`).
- All markdown files pass linting (`mise run lint:md`).
- Existing main specs pass strict validation
  (`openspec validate --specs --strict`).
