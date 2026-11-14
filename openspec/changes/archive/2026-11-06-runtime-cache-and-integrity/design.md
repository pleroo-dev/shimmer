# Design: Runtime Cache, Integrity Checks, and Debug Telemetry

## Context

See `proposal.md` for background and motivation. Sourcing dotfile snippets in
shell initialization files (`.bashrc` / `.zshrc`) through dynamic filesystem
loops causes startup delays and risks silently executing tampered scripts. This
design introduces a compiled startup manifest (`config.rc`), checksum tracking,
gated auto-updates, and interactive debug telemetry.

## Goals / Non-Goals

**Goals:**

- Generate a standalone, self-validating `${TARGET_DIR}/shimmer/config.rc`
  manifest.
- Track canonical targets and checksums for `profile.d` (sourced) and `bin`
  (monitored for integrity without execution).
- Support 4 integrity modes: `halt`, `skip`, `warn`, and `auto-update`.
- Prevent silent hash laundering by gating `auto-update` to interactive TTY
  sessions or explicit `SHIMMER_CI=1`.
- Support startup profiling via `SHIMMER_DEBUG_MODE=time` (single-line telemetry)
  and `SHIMMER_DEBUG_MODE=stutter` (interactive step debugger).
- Provide `--mode=snapshot` to compile the manifest without modifying symlinks.

**Non-Goals:**

- Caching or backing up target file contents (only states and hashes are tracked).
- Executing or testing binaries during shell initialization.

## Decisions

### Decision 1: Self-Contained Manifest and Step-Zero Self-Integrity Check

`shimmer` compiles `${TARGET_DIR}/shimmer/config.rc` as a portable POSIX script,
alongside a sidecar hash file `${TARGET_DIR}/shimmer/config.rc.hash`.

The manifest records target records in a compact format:

- `P <canonical_path> <checksum>`: Profile script to be validated and sourced.
- `B <canonical_path> <checksum>`: Executable to be validated without execution.

Users source this file directly in their `.bashrc` or `.zshrc`:

```sh
. "${HOME}/.local/shimmer/config.rc"
```

As step zero of execution, `config.rc` verifies its own checksum against
`config.rc.hash`. If any mismatch or tampering is detected, `config.rc` halts
session startup immediately on `stderr` regardless of `SHIMMER_INTEGRITY_MODE`.

### Decision 2: Four-Mode Integrity State Machine

Sourcing `config.rc` verifies recorded hashes using `cksum` against current disk
state according to `SHIMMER_INTEGRITY_MODE=[halt|skip|warn|auto-update]`:

- `halt`: Aborts immediately on any mismatch. Nothing further is loaded.
- `skip`: Skips sourcing mismatched `profile.d` files while loading verified
  ones; emits a summary of skipped files after loading.
- `warn` (default): Sources scripts anyway and displays a warning summary after
  loading completes.
- `auto-update`: Updates the stored hash in `config.rc`, sources the script,
  and displays an update notice after loading completes.

### Decision 3: Anti-Laundering TTY & CI Gates

To ensure automated background processes (cron, editor subshells, git hooks)
cannot silently launder altered scripts into trusted hashes, `auto-update` is
strictly gated:

```sh
_can_update=0
case "$-" in
  *i*) test -t 0 && test -t 1 && _can_update=1 ;;
esac
test "${SHIMMER_CI:-0}" = "1" && _can_update=1

if test "$_shimmer_mode" = "auto-update" && test "$_can_update" -eq 0; then
  _shimmer_mode="warn"
fi
```

### Decision 4: Startup Profiling and Stutter Debugger

`SHIMMER_DEBUG_MODE` controls telemetry output prior to script sourcing:

- `time`: Measures elapsed execution time. Probes `date --help >/dev/null 2>&1`
  to check for GNU date `%s%N` support, falling back to standard `%s`. Formats
  single-line output: `[<duration>] [<abbrev_hash>] <subdir/path>`.
- `stutter`: Formats the single-line telemetry and pauses before loading the next
  script:

  ```sh
  printf 'continue stutter? [Y] ' >&2
  read -r _resp </dev/tty
  case "$_resp" in
    "" | [Yy] | [Yy][Ee][Ss]) ;;
    *) return 1 2>/dev/null || exit 1 ;;
  esac
  ```

### Decision 5: Snapshot Mode (--mode=snapshot)

A new `--mode=snapshot` option compiles `config.rc` based on current target
links without creating or deleting symlinks. `shimmer --mode=apply` also compiles
`config.rc` upon completion.

### Decision 6: Command-Line Help and Documentation (--help, -h)

When invoked with `--help` or `-h`, `shimmer` outputs a complete manual page
documenting options, environment variables, session manifest integration,
integrity modes, debug telemetry, and examples, exiting with status 0.

## Risks / Trade-offs

- **High-resolution timing on macOS:** BSD date lacks `%s%N`.
  → *Mitigation:* Automatically probe GNU date capability, fall back gracefully
  to standard `%s`, and document `brew install coreutils` in documentation.
- **Startup performance overhead:** Checksumming files on every terminal launch.
  → *Mitigation:* POSIX `cksum` on local files takes < 5ms for typical dotfile
  trees; `config.rc` uses direct physical paths to avoid globbing.
