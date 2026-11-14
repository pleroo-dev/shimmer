# Shimmer

A lightweight, POSIX-compliant shim and symlink manager designed to link
modular package subtrees into standard destination prefixes (such as
`${HOME}/.local`).

## Overview

`shimmer` scans package directories within the repository and manages relative
symlinks (`ln -s -r`) pointing to files under category directories such as `bin`
and `profile.d`.

Package directories are discovered by inspecting immediate subdirectories under
the repository source directory, explicitly excluding hidden directories (`.*`)
and scratch directories (`_*`).

## Linking & Collision Rules

### Category Namespacing

- **`profile.d/`**: Links are always created with a package prefix
  (`${pkg}--${basename}`) to ensure that shell initialization scripts from
  different packages do not collide.
- **`bin/`**:
  - Unique commands across packages are linked as bare `${basename}`.
  - If a duplicate command name is provided by multiple packages, `shimmer`
    falls back to creating namespaced links (`${pkg}--${basename}`) for all
    instances and issues a conflict warning to `stderr`.

### External File Coexistence

When an item already exists at the destination path and does not point into the
source repository (such as an external executable or external symlink):

- `shimmer` preserves the existing file or symlink unmodified.
- The incoming package source is linked with the fallback `${pkg}--${basename}`
  name.
- An informative warning is emitted to `stderr`.

## Command-Line Syntax

`shimmer` follows strict POSIX option precedence: all options must precede
positional category arguments.

```sh
shimmer [OPTIONS] [CATEGORIES...]
```

### Options

| Option | Default | Description |
| :--- | :--- | :--- |
| `--mode=<mode>` | `apply` | Action mode: apply, remove, snapshot. |
| `--source-dir=<path>` | Auto | Source repository root. |
| `--target-dir=<path>` | `${HOME}/.local` | Destination prefix root. |
| `--state-dir=<path>` | `${HOME}/.local/state` | Directory for lock files. |
| `--max-hash=<bytes>` | `1048576` | Max size for content hashing (1MB). |

### Environment Variables

- `SHIMMER_MODE`: Default operation mode (`apply`, `remove`, or `snapshot`).
- `SHIMMER_TARGET`: Primary destination prefix override (fallbacks:
  `LOCAL_PREFIX`, `TARGET_DIR`).
- `SHIMMER_CATEGORIES`: Default categories (fallback `SHIMMER_SUBDIRS`).
- `SHIMMER_SOURCE_DIR`: Source repository root override.
- `SHIMMER_MAX_HASH`: Maximum size threshold for content hashing.

## Process Locking

To prevent race conditions during concurrent runs, `shimmer` acquires an atomic
lock file at `${state_dir}/shimmer-<HASH>.lock` (using POSIX `cksum` on the
source directory). The lock is automatically released on exit or termination
signals (`INT`, `TERM`, `HUP`). Stale locks from dead processes are
automatically reclaimed.

## Session Startup Manifest & Integrity Checks

`shimmer` compiles a standalone session manifest at
`${SHIMMER_MANIFEST_DIR:-${XDG_STATE_HOME:-~/.local/state}/shimmer}/manifest.tsv`
upon `apply` or `snapshot`. Instead of dynamic directory loops, source the
self-hosted loader script in `.bashrc` or `.zshrc`:

```sh
. "${HOME}/.local/profile.d/shimmer--load-manifest.sh"
```

### Integrity Modes

Governed by `SHIMMER_INTEGRITY_MODE=[halt|skip|warn|auto-update]` (default `warn`):

- **`halt`**: Aborts session sourcing immediately if any checksum mismatch occurs.
- **`skip`**: Skips loading modified `profile.d` scripts while loading verified
  scripts, reporting skips after loading.
- **`warn`**: Sources scripts and displays an integrity warning banner after
  loading completes.
- **`auto-update`**: Automatically updates stored checksums in `manifest.tsv`,
  loads scripts, and reports updates after loading completes.

### Size-Thresholded Signatures & Large Binary Bypass

`manifest.tsv` records composite signatures (`mtime:size:[checksum]`):

- Files at or below `--max-hash` (`SHIMMER_MAX_HASH`, default `1048576` / 1MB)
  are verified with full content checksums.
- Files exceeding `--max-hash` (e.g. large compiled binaries in `bin/`) record
  `mtime:size:` with the checksum omitted, verifying instantly via $O(1)$
  filesystem metadata without disk read overhead.

### Anti-Laundering Security Gate

To prevent background scripts or compromised dependencies from laundering
tampered hashes, `auto-update` is strictly gated to interactive TTY sessions
(`-t 0 && -t 1`) or explicit CI runs (`SHIMMER_CI=1`). In non-interactive
contexts (cron, editor subshells, IDEs), `auto-update` safely degrades to `warn`.

### Startup Debug Profiling

Debug instrumentation is controlled via `SHIMMER_DEBUG_MODE`:

- **`time`**: Measures per-script execution duration and outputs a single-line
  telemetry record: `[<duration>] [<hash>] <relative_path>`.
- **`stutter`**: Outputs telemetry and interactively pauses between each script:
  prompts `continue stutter? [Y]` on `stderr`, proceeding on Enter or `Y`/`y`.

*Tip for macOS users:* High-resolution millisecond timing requires GNU date
(`brew install coreutils`); otherwise, standard integer second resolution is
used.

## Usage Examples

Run in apply mode with default categories into `${HOME}/.local`:

```sh
./shimmer/bin/shimmer
```

Apply only the `bin` category:

```sh
./shimmer/bin/shimmer bin
```

Recompile the session manifest without modifying symlinks:

```sh
./shimmer/bin/shimmer --mode=snapshot
```

Remove all managed symlinks pointing back to this repository:

```sh
./shimmer/bin/shimmer --mode=remove
```

Remove only `profile.d` symlinks:

```sh
./shimmer/bin/shimmer --mode=remove profile.d
```

Specify custom source and target directories:

```sh
./shimmer/bin/shimmer --target-dir=/opt/tools bin
```

## Development & Testing

Developer workflows are managed by [mise](https://mise.jdx.dev/):

```sh
# Run Bats test suite
mise run test

# Run ShellCheck static analysis
mise run lint

# Verify shell formatting with shfmt
mise run lint:fmt

# Apply shell formatting
mise run fmt

# Lint documentation and OpenSpec artifacts
mise run lint:md

# Run full CI verification suite
mise run ci
```
