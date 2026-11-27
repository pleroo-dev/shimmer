# Design

## Context

`scripts/build.sh` currently writes `main()` into `bin/shimmer` via a heredoc `cat <<'ENTRYPOINT_EOF' >>"${OUTPUT_BIN}"`. This prevents `main()` from being sourced or unit-tested directly by Bats without building the binary first. Moving `main()` to `lib/main.sh` keeps all application logic in `lib/` and makes `scripts/build.sh` a pure bundler.

`README.md` documents `[aliases]` in `sources.list`, which was removed in earlier refactors, and describes `.lock` single-file locks rather than `.lock.d` directory locks.

## Goals / Non-Goals

**Goals:**
- Extract `main()` into `lib/main.sh`.
- Reconcile `README.md` with current codebase features.
- Provide unit tests for `lib/main.sh`.

**Non-Goals:**
- Changing CLI arguments or mode handling behavior.

## Decisions

### Decision 1: `lib/main.sh` Architecture
- Extract `main()` verbatim from `scripts/build.sh` into `lib/main.sh`.
- Guard the invocation at the bottom with:

  ```sh
  if test "${SHIMMER_SOURCED:-0}" != "1"; then
    main "$@"
  fi
  ```

  Or since `scripts/build.sh` appends `main "$@"` at the end, `lib/main.sh` can simply define `main()`, and `scripts/build.sh` emits the single invocation line `main "$@"`.
- **Choice**: `lib/main.sh` defines `main()`. Unit tests can source `lib/main.sh` and call `main` with mock arguments.

### Decision 2: README Reconciliation
- Remove `[aliases]` code blocks and descriptions.
- Update locking section to describe atomic `${state_dir}/shimmer-<CKSUM>.lock.d` directories with PID inspection.
