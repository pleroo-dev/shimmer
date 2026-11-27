# Proposal

## Why

Following the slopnought audit, two maintainability items need immediate resolution:
1. `README.md` documents a pruned `[aliases]` section and legacy `.lock` file paths instead of atomic `.lock.d` directory locks.
2. `scripts/build.sh` embeds the CLI entrypoint dispatch function `main()` in an inline heredoc, preventing direct Bats unit testing and static analysis of entrypoint behavior.

Extracting `main()` into `lib/main.sh` modularizes the entrypoint, and updating `README.md` eliminates documentation drift.

## What Changes

- Extract the CLI `main()` entrypoint function from `scripts/build.sh` into `lib/main.sh`.
- Update `scripts/build.sh` to include `main` in the module bundle loop.
- Add unit test `test/unit/lib/main.bats` to verify `main()` dispatch behavior.
- Reconcile `README.md` by removing `[aliases]` documentation, updating lock documentation to `.lock.d` directory locks, and noting deployment of `path-delta.sh`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `developer-tooling`: Updates modular bundling build tasks to include `lib/main.sh`.

## Impact

- **Affected code**: `lib/main.sh` (new), `scripts/build.sh`, `README.md`, `test/unit/lib/main.bats` (new).
- **Tooling**: Enables direct static analysis of `main()` with ShellCheck and direct testing with Bats.
