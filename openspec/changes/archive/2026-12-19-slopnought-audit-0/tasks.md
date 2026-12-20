# Tasks

## 1. Multi-Source `shimmer remove`, Glob-Safe `link__list`, and Shared Link API

- [x] 1.1 Promote `_link__resolve_hop`, `_link__check_category`, and `_link__is_owned` to public `link__resolve_hop`, `link__check_category`, and `link__is_owned` in `lib/link.sh`, replace the duplicated ownership loops in `link__remove` and `lib/manifest.sh` (`manifest__compile`), and update `lib/refactor.sh` to call `link__check_category`, verifying `shellcheck -s sh lib/link.sh lib/manifest.sh lib/refactor.sh` passes.
- [x] 1.2 Add `CMD__SOURCE_DIR_EXPLICIT` (`0`/`1`) in `lib/opts.sh`, wire it through `lib/main.sh` into `link__remove` so `sources.list` is honored by default and single-root scoping occurs only when `--source-dir` or `SHIMMER_SOURCE_DIR` is explicit, and wrap category iteration in `link__list` with `set -f`/`set +f`, verifying `shellcheck -s sh lib/opts.sh lib/main.sh lib/link.sh` passes.
- [x] 1.3 Add unit and integration tests in `test/unit/lib/opts.bats`, `test/unit/lib/link.bats`, `test/integration/01_cli_modes.bats`, and `test/integration/sources.bats` covering `CMD__SOURCE_DIR_EXPLICIT`, multi-source `shimmer remove`, explicit `--source-dir` remove, and wildcard `shimmer list '*'`, verifying those Bats files pass.

## 2. Unified Loader Teardown and Strict `SHIMMER_DEBUG_MODE`

- [x] 2.1 Consolidate all four `unset`/`unset -f` exit paths in `profile.d/load-manifest.sh` into a single `_shimmer_teardown` helper (removing dead `_shimmer_max_cksum` and `_shimmer_sort_args`, unsetting itself last), and restrict `SHIMMER_DEBUG_MODE` strictly to `timed` and `paused` (retiring `time` and `stutter`), verifying `shellcheck -s sh profile.d/load-manifest.sh` passes.
- [x] 2.2 Remove the legacy `stutter` alias note from `README.md` and update `test/integration/04_manifest_loader.bats` to verify `paused` accept and cancel paths leave zero leaked `_shimmer_*` vars/functions and that `time`, `stutter`, and unknown values produce no telemetry or prompt, verifying `bats test/integration/04_manifest_loader.bats` and `mise run lint:md` pass.

## 3. Deduplication and Twin-Copy Sync Documentation

- [x] 3.1 Extract `_opts__parse_dir_action` in `lib/opts.sh` (and fix the stale `# Apply default categories (bin lib profile.d)` help example) and `_refactor__link_category` in `lib/refactor.sh`, verifying `bats test/unit/lib/opts.bats test/unit/lib/refactor.bats` passes.
- [x] 3.2 Update the stale `manifest.cksum` docstring in `lib/manifest.sh`, add inline rationale comments to `# shellcheck disable=SC2034` lines in `lib/log.sh`, `lib/source.sh`, and `lib/refactor.sh`, and add symmetric `# SYNC CONTRACT:` comments linking `_manifest__stat_meta` with `_shimmer_stat_meta`, `lib/lock.sh` with `_shimmer_publish`, and `manifest__ownership` with `_shimmer_capture`, verifying `shellcheck -s sh lib/*.sh profile.d/load-manifest.sh` passes.

## 4. Dead Code Removal and Script Hygiene

- [x] 4.1 Delete unused vendored `scripts/shdoc`, remove dead `has_delta` and `reorder_count` variables in `lib/debug/path-delta.sh`, and add `.ryl_cache/` to `.gitignore`, verifying `bats test/integration/path_delta.bats` passes and `scripts/shdoc` no longer exists.
- [x] 4.2 Harden `scripts/curate-shell-manifest.sh` to use `mktemp` with `trap` cleanup and bracketless `test` conditionals, verifying `shellcheck -s sh scripts/curate-shell-manifest.sh` and `shfmt -ln posix -i 2 -ci -d scripts/curate-shell-manifest.sh` pass.

## 5. Bundle Rebuild and End-to-End Verification

- [x] 5.1 Run `mise run fmt`, `mise run build`, `mise run ci`, and `openspec validate slopnought-audit-0 --strict` to confirm formatting, deterministic bundling, ShellCheck, `yamllint`, `markdownlint-cli2`, all Bats tests, and strict OpenSpec validation pass with zero warnings or errors.
- [x] 5.2 Run `mise run ci::docker` (where Docker is available) to confirm all four POSIX shell matrix shards (`bash`, `dash`, `ksh`, `yash`) pass cleanly.

## Workflow follow-up

- Archive `slopnought-audit-0` via `openspec-archive-change` once implementation and review are complete.
- Track 3 structural decomposition (`link__apply` and `profile.d/load-manifest.sh` driver refactor) remains a separate follow-up change.
