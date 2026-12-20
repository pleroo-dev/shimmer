# Proposal

## Why

Track 3 was deliberately deferred from `slopnought-audit-0` to keep the prior cleanup small and reviewable. Two oversized procedural units remain: `link__apply` in `lib/link.sh` (~290 lines mixing six distinct phases in a single scope) and `profile.d/load-manifest.sh` (544 lines with ~240 lines of top-level procedural code that lags the modular driver intent in `openspec/specs/runtime-integrity/spec.md`). Breaking both into cohesive single-responsibility helpers improves readability, testability, and safe maintenance without changing any external behavior.

## What Changes

- **Decompose `link__apply` in `lib/link.sh`**: Split the monolithic body into seven single-responsibility `_link__*` phase helpers (`_link__pad_width`, `_link__discover_candidates`, `_link__detect_external_collisions`, `_link__plan_category`, `_link__validate_plan`, `_link__prune_stale`, `_link__install_plan`), preserving the existing subshell execution boundary and exact stdout, stderr, and exit semantics.
- **Refactor `profile.d/load-manifest.sh` into a modular driver architecture**: Extract cohesive `_shimmer_*` single-purpose functions (`_shimmer_detect_invocation`, `_shimmer_init_state`, `_shimmer_gate_auto_update`, `_shimmer_verify_entries`, `_shimmer_emit_eval_entry`, `_shimmer_source_entry`, `_shimmer_process_queue`, `_shimmer_emit_summary`, `_shimmer_run`) orchestrated behind a single centralized `_shimmer_teardown` exit wrapper, preserving zero-fork hot-path execution, exact eval-stream and direct-sourcing parity, `# SYNC CONTRACT:` annotations, and zero leaked `_shimmer_*` variables or functions across all exit paths.
- **Annotate remaining ShellCheck suppressions in touched files**: Add concise inline rationale comments to the bare `# shellcheck disable` directives inside `lib/link.sh` and `profile.d/load-manifest.sh`.
- **Add targeted regression and characterization tests**: Extend `test/unit/lib/link.bats` to test extracted planning/validation helpers directly, and extend `test/integration/04_manifest_loader.bats` to assert zero leaked `_shimmer_*` variables and functions across normal completion, tamper halt, integrity `halt`, and `paused` cancellation paths.
- **Out of scope (deferred)**: Cross-module global coupling cleanup (`_overlay_parent` in `lib/main.sh`, implicit globals in `lib/source.sh` and `lib/manifest.sh`, `eval` argument marshaling), `scripts/build.sh` vs `scripts/next-version.sh` version-validation deduplication, `refactor__parse_items` delimiter handling, and `lock__release` retry sleep duration.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. This is a behavior-preserving structural refactor (`skip_specs: true` is set in `.openspec.yaml`); existing specs already cover all observable behaviors and modular loader architecture.

## Impact

- **Source modules**: `lib/link.sh`, `profile.d/load-manifest.sh`, and deterministically bundled `bin/shimmer`.
- **Tests**: `test/unit/lib/link.bats` and `test/integration/04_manifest_loader.bats`.
- **Release posture**: Non-breaking internal refactor on Contract 1. No CLI flags, output formats, manifest v1 schema, or release-contract behavior changes.
