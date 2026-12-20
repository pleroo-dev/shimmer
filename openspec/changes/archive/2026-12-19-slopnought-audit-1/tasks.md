# Tasks

## 1. Decompose `link__apply` in `lib/link.sh`

- [x] 1.1 Extract `_link__pad_width`, `_link__discover_candidates`, `_link__detect_external_collisions`, `_link__plan_category`, `_link__validate_plan`, `_link__prune_stale`, and `_link__install_plan` from `link__apply` in `lib/link.sh`, add inline rationale to `lib/link.sh`'s bare `# shellcheck disable=SC2086` directive, and verify `shellcheck -s sh lib/link.sh` and `bats test/unit/lib/link.bats test/integration/01_cli_modes.bats test/integration/02_collisions.bats test/integration/sources.bats` pass.
- [x] 1.2 Add focused unit tests in `test/unit/lib/link.bats` exercising extracted planning and validation helpers (`_link__pad_width` minimum width and 3-digit widening, `_link__validate_plan` conflicting destination rejection), verifying `bats test/unit/lib/link.bats` passes.

## 2. Refactor `profile.d/load-manifest.sh` into Modular Driver Architecture

- [x] 2.1 Extract `_shimmer_detect_invocation`, `_shimmer_init_state`, `_shimmer_gate_auto_update`, `_shimmer_verify_entries`, `_shimmer_emit_eval_entry`, `_shimmer_source_entry`, `_shimmer_process_queue`, `_shimmer_emit_summary`, and `_shimmer_run` in `profile.d/load-manifest.sh` with a single top-level `_shimmer_teardown` wrapper, preserve all three `# SYNC CONTRACT:` comments, add inline rationale to bare `# shellcheck disable` directives, and update `_shimmer_teardown` to unset every `_shimmer_*` variable and function, verifying `shellcheck -s sh profile.d/load-manifest.sh` passes.
- [x] 2.2 Expand `test/integration/04_manifest_loader.bats` teardown assertions to verify zero leaked `_shimmer_*` functions and variables across normal completion, tamper halt, integrity `halt`, and `paused` cancel paths, verifying `bats test/integration/04_manifest_loader.bats test/integration/eval_stream.bats` passes.

## 3. Bundle Rebuild and Full Matrix Verification

- [x] 3.1 Run `mise run fmt`, `mise run build`, `mise run ci`, and `openspec validate slopnought-audit-1 --strict` to confirm formatting, deterministic bundling, ShellCheck, `yamllint`, `markdownlint-cli2`, all Bats tests, and strict OpenSpec validation pass cleanly.
- [x] 3.2 Run `mise run ci::docker` to verify all four POSIX shell shards (`bash`, `dash`, `ksh`, `yash`) pass with zero failures, confirming POSIX function sourcing, `paused` FD 3 redirection, and teardown parity across shells.

## Workflow follow-up

- Archive `slopnought-audit-1` via `/openspec-archive-change slopnought-audit-1` once implementation and review are complete.
