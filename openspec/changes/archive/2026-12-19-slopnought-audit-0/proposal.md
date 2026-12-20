# Proposal

## Why

The `/slopnought-audit` review surfaced three spec/correctness bugs (multi-source `shimmer remove` ignoring `sources.list`, `paused`-mode cancellation leaking ~40 `_shimmer_*` variables and `_shimmer_quote_word`, and broken/obsolete `time`/`stutter` debug aliases), cross-module private calls with 3x duplicated symlink ownership logic, wildcard expansion in `link__list`, predictable `/tmp` naming in `scripts/curate-shell-manifest.sh`, and dead vendored `scripts/shdoc` plus spec drift. Addressing these tracks now resolves real bugs and eliminates dead/duplicated code while deferring the larger structural decomposition of `link__apply` and `profile.d/load-manifest.sh` (Track 3) to a separate, readability-focused follow-up change.

## What Changes

- **Multi-source `shimmer remove` fix**: Track whether the source root came from an explicit `--source-dir` / `SHIMMER_SOURCE_DIR` override (`CMD__SOURCE_DIR_EXPLICIT`) so `link__remove` honors `sources.list` by default and scopes removal to one root only when explicitly requested.
- **Unified loader teardown**: Consolidate all exit paths in `profile.d/load-manifest.sh` behind a single `_shimmer_teardown` helper, fixing the `paused`-cancel leak and dropping dead `unset` names.
- **Retire `time` and `stutter` debug aliases**: Restrict `SHIMMER_DEBUG_MODE` strictly to `timed` and `paused`, ignoring unrecognized values cleanly (pre-public cleanup; treated as non-breaking on Contract 1).
- **Wildcard-safe `link__list`**: Disable pathname expansion (`set -f`) around category iteration in `link__list`.
- **Shared link API and deduplication**: Promote `link__is_owned`, `link__resolve_hop`, and `link__check_category` to public module helpers and remove 3x duplicated ownership matching across `link__apply`, `link__remove`, and `manifest__compile`. Deduplicate `dir` subcommand parsing in `lib/opts.sh`, `_link__default_prefix` in `lib/link.sh`, and the `bin`/`profile.d` overlay install loops in `lib/refactor.sh`.
- **Standalone twin-copy sync contracts**: Document symmetric "keep in sync" contracts across `lib/` and standalone `profile.d/load-manifest.sh` (`stat_meta`, lock guard, and manifest v1 header verification).
- **Script hardening**: Switch `scripts/curate-shell-manifest.sh` to `mktemp` with `trap` cleanup and bracketless `test`.
- **Dead code and drift cleanup**: Remove vendored `scripts/shdoc` (27 KB) and drop `shdoc` requirements from `developer-tooling` and `shell-standards` specs; remove unused `has_delta`/`reorder_count` in `lib/debug/path-delta.sh`; fix stale docstrings/help (`lib/manifest.sh`, `lib/opts.sh`, `dockerfile.ci` casing in `developer-tooling/spec.md`, `# shellcheck disable` rationale comments); ignore `.ryl_cache/` in `.gitignore`.
- **Regression tests**: Add unit and integration Bats tests covering multi-source `shimmer remove`, explicit `--source-dir` remove, `paused` accept/cancel teardown, strict `SHIMMER_DEBUG_MODE` values, and `link__list` glob safety.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `symlink-distribution`: Clarify multi-source vs explicit `--source-dir` `remove` scoping and wildcard-safe `list` category handling.
- `runtime-integrity`: Restrict `SHIMMER_DEBUG_MODE` to `timed` and `paused` (retiring `time` and `stutter`) and require clean teardown on `paused`-mode cancellation.
- `developer-tooling`: Remove `shdoc` toolchain and API-doc requirements, and align `dockerfile.ci` casing and `bats`-only Docker image caching.
- `shell-standards`: Remove the `API documentation with shdoc` requirement.

## Impact

- **Source modules**: `lib/opts.sh`, `lib/main.sh`, `lib/link.sh`, `lib/manifest.sh`, `lib/refactor.sh`, `lib/log.sh`, `lib/source.sh`, `lib/debug/path-delta.sh`, `profile.d/load-manifest.sh`, and bundled `bin/shimmer`.
- **Scripts & repo hygiene**: `scripts/curate-shell-manifest.sh`, deleted `scripts/shdoc`, `README.md`, and `.gitignore`.
- **Tests**: `test/unit/lib/link.bats`, `test/unit/lib/opts.bats`, `test/integration/01_cli_modes.bats`, `test/integration/04_manifest_loader.bats`, and `test/integration/sources.bats`.
- **Release posture**: Pre-public Contract 1 cleanup (`v1.202612.1`). Track 3 structural decomposition of `link__apply` and `profile.d/load-manifest.sh` is intentionally deferred.
