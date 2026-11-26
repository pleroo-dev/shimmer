# Design

## Context

See `proposal.md` for background and motivation. The legacy monolithic `shimmer` script and its 14 tests were removed. The replacement implementation must satisfy the four OpenSpec specifications (`shell-standards`, `symlink-distribution`, `runtime-integrity`, and `developer-tooling`) while keeping development modular and the distributed executable standalone and self-contained.

## Goals / Non-Goals

**Goals:**
- Decompose system functions into modular, single-responsibility files under `lib/`.
- Provide a `mise run build` task that bundles `lib/*.sh` and a pre-generated `getoptions` parser into `bin/shimmer`.
- Fully support all operational modes (`apply`, `snapshot`, `remove`/`rm`/`r`), dual flag syntax, and category selection.
- Implement session manifest compilation and the tamper-evident profile loader (`load-manifest.sh`).
- Build a fresh test suite with isolated unit tests (`test/unit/lib/*.bats`) and scenario-driven integration tests (`test/integration/*.bats`).

**Non-Goals:**
- Supporting non-POSIX shells or external runtime dependencies beyond standard POSIX utilities (`test`, `cksum`, `sed`, `awk`, `stat`).
- Runtime modular sourcing in production: the distributed executable is completely self-contained.

## Decisions

### 1. Module Layout under `lib/`
- **Modules**:
  - `lib/log.sh`: Diagnostic logging and formatted warning/error helpers.
  - `lib/lock.sh`: Atomic process locking using `cksum`-derived locks in `${XDG_STATE_HOME}/shimmer`.
  - `lib/opts.sh`: Option parsing definitions and stage-to-config normalization.
  - `lib/link.sh`: Package scanning, collision detection, and relative symlink creation.
  - `lib/manifest.sh`: Session manifest and sidecar hash compilation.
- **Namespacing**: Double underscores (`<namespace>__<action>`) with private helpers prefixed by `_<namespace>__<action>`.
- **Alternatives considered**: Single monolithic file (rejected: poor testability and maintenance); runtime module sourcing via `LOCAL_PREFIX/lib` (rejected: complicates self-hosting and installation).

### 2. Standalone Binary Assembly via Mise Build Task
- `mise run build` executes a build script or concatenation pipeline:
  1. Generates the `getoptions` parser function.
  2. Inlines `lib/*.sh` modules.
  3. Appends the `main` entrypoint dispatching based on `CMD__MODE`.
  4. Emits `bin/shimmer` with `chmod +x`.
- **Alternatives considered**: Dynamic sourcing during development and static build for release (rejected: creates drift between dev and test). Testing will run against the built binary for integration and against `lib/*.sh` for unit tests.

### 3. Option Parsing with Pre-generated `getoptions`
- Uses a specification block in `lib/opts.sh` pre-compiled into a POSIX parser function `opts__parse()`.
- Supports dual flag syntax (`--target-dir=/path` and `--target-dir /path`), short flags (`-t /path`), and positional verbs (`apply`, `snapshot`, `remove`, `rm`, `r`).

### 4. Test Suite Rebuild Strategy
- **Unit Tests (`test/unit/lib/*.bats`)**:
  - Source individual `lib/*.sh` modules directly in isolation.
  - Verify pure logic (e.g. lock PID parsing, collision detection arrays/lists, relative path calculation).
- **Integration Tests (`test/integration/*.bats`)**:
  - Test the built `bin/shimmer` and `profile.d/load-manifest.sh` against the end-to-end scenarios defined in `symlink-distribution` and `runtime-integrity`.

## Risks / Trade-offs

- **[Risk]** Built executable gets out of sync with modular source edits during development.
  - **Mitigation**: Hook the `build` task as a prerequisite of the `test` and `ci` tasks in `.mise.toml`.
- **[Risk]** Differences in `stat` flags across macOS (BSD `stat -f '%m:%z'`) and Linux (GNU `stat -c '%Y:%s'`).
  - **Mitigation**: Encapsulate filesystem metadata inspection in `manifest__file_stat()` with dynamic fallback detection.

## Migration Plan

1. Scaffold `lib/` topical modules.
2. Build unit tests in `test/unit/lib/`.
3. Configure `mise run build` to generate `bin/shimmer`.
4. Reimplement `profile.d/load-manifest.sh`.
5. Build integration tests in `test/integration/`.
6. Remove any obsolete files and verify full test pass under `mise run ci`.
