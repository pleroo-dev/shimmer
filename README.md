# Shimmer

A lightweight, POSIX-compliant shim and symlink manager designed to link
modular package subtrees into standard destination prefixes (such as
`${HOME}/.local`).

## Overview

`shimmer` scans package directories and manages relative symlinks (`ln -s -r`)
pointing to files under category directories such as `bin` and `profile.d`.

Package sources are resolved from `${XDG_CONFIG_HOME:-~/.config}/shimmer/sources.list`
(or fallback `${XDG_STATE_HOME:-~/.local/state}/shimmer/sources.list`). Multiple
source repositories can be registered, each with configurable sequence numbers and
namespace prefixes (defaulting to `<parent>-<source_basename>` when omitted).

## Source Directory Management

Manage persistent source directories with `shimmer dir` subcommands:

```sh
# Add a persistent package source root
shimmer dir add /path/to/my-packages

# Add source with sequence ordering and custom link prefix
shimmer dir add ~/work/tools sequence=10 prefix=work

# Remove a source directory and prune owned links
shimmer dir rm /path/to/my-packages

# List configured sources and package candidates
shimmer list
# Or: shimmer dir list
```

In `sources.list`, declarative `[sources]` entries configure persistent package roots:

```ini
[sources]
path=~/dotfiles
path=~/my-tools sequence=10 prefix=tools
path=/opt/corp-tools sequence=20 as=corp
```

When `prefix=` (or `as=`) is omitted, Shimmer derives `<parent>-<source_basename>` from
the canonical `realpath` of the source directory (falling back to `<source_basename>`
when the parent directory is `/`).

## Linking & Collision Rules

### Category Namespacing

- **`profile.d/`**: Links are created using the containment format
  `${padded_seq}--${prefix}--${pkg}--${basename}`, where `${padded_seq}` is
  zero-padded to match the widest configured sequence (minimum 2 digits, e.g. `50`,
  widening to 3+ digits when any active sequence is `>= 100`) and `${prefix}` is
  the source's `prefix=`/`as=` value or `<parent>-<source_basename>` default.
  Root-level `profile.d/` files without a `<pkg>` subdirectory omit `${pkg}`
  (`${padded_seq}--${prefix}--${basename}`), and `load-manifest.sh` is always
  linked as `shimmer--load-manifest.sh`.
- **`bin/`**:
  - Unique commands across packages are linked as bare `${basename}` when no
    explicit `prefix=`/`as=` override is configured on the source.
  - When `prefix=` or `as=` is explicitly set on a source, links are namespaced
    as `${prefix}--${pkg}--${basename}` (or `${prefix}--${basename}` for root
    overlays).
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
| `--mode=<mode>` | `apply` | Action mode: apply, remove, cksum, list, refactor, or dir. |
| `--source-dir=<path>` | Auto | Source repository root. |
| `--target-dir=<path>` | `${HOME}/.local` | Destination prefix root. |
| `--state-dir=<path>` | `${HOME}/.local/state` | Directory for lock files. |
| `--max-cksum=<bytes>` | `1048576` | Max size for content checksumming (1MB). |
| `-a, --as=<name>` | Auto | Overlay namespace identity for `refactor` mode. |
| `-b, --bin=<files>` | None | Binary files or directories to link into overlay `bin/`. |
| `-p, --profile=<files>` | None | Profile scripts or directories to link into overlay `profile.d/`. |

### Source Refactor Overlays

Shimmer can adapt third-party directories or application bundles (such as `/Applications/iTerm.app/Contents/Resources/utilities`) into Shimmer without mutating upstream directories.

Using `shimmer refactor`, Shimmer creates a shadow package under `${XDG_CONFIG_HOME}/shimmer/refactor/<as>/` populated with pure relative symlinks, registers the overlay in `sources.list`, and reconciles links into `${TARGET_DIR}`:

```sh
# Refactor an application bundle utility directory
shimmer refactor --as=iterm-utils --bin=/Applications/iTerm.app/Contents/Resources/utilities

# Refactor individual tools with inline renaming and profile scripts
shimmer refactor --as=devops \
  --bin=/opt/scripts/deploy-helper.sh:deploy,/opt/scripts/build.sh \
  --profile=/opt/scripts/env.sh
```

Features:
- **Universal `--as` Identity**: Sets the overlay package name and prefix. If omitted, it is inferred from Git repository root or parent directory name.
- **Directory Expansion**: Passing a directory directly to `--bin` or `--profile` expands all contained regular files.
- **Inline Renaming**: Using `FILE:alias` syntax links the command under the custom alias name.
- **Pure Relative Symlinks**: Links within the overlay use POSIX relative symlinks computed via `link__make_relative` (no non-standard `ln -r`).
- **Automatic Registration**: The overlay is committed to `sources.list` (`path=... as=<as>`) and reconciled immediately (linking binaries as `<as>--<cmd>` and profile scripts as `<padded_seq>--<as>--<script>`).

### Environment Variables

- `SHIMMER_MODE`: Default operation mode (`apply`, `remove`, `cksum`, or `list`).
- `SHIMMER_TARGET`: Primary destination prefix override (fallbacks:
  `LOCAL_PREFIX`, `TARGET_DIR`).
- `SHIMMER_CATEGORIES`: Default categories (fallback `SHIMMER_SUBDIRS`).
- `SHIMMER_SOURCE_DIR`: Source repository root override.
- `SHIMMER_MAX_CKSUM`: Maximum size threshold for content checksumming.

## Process Locking

To prevent race conditions during concurrent runs, `shimmer` acquires an atomic
lock directory at `${state_dir}/shimmer-<CKSUM>.lock.d` (using POSIX `cksum` on the
target directory) with a `pid` record. The lock is automatically released on exit
or termination signals (`INT`, `TERM`, `HUP`). Stale locks from dead processes are
automatically reclaimed.

## Session Startup Manifest & Integrity Checks

`shimmer` compiles a standalone session manifest at
`${SHIMMER_MANIFEST_DIR:-${XDG_STATE_HOME:-~/.local/state}/shimmer}/manifest.tsv`
(with sidecar checksum file `manifest.cksum`) upon `apply` or `cksum`. Instead of
dynamic directory loops, source the self-hosted loader script in `.bashrc` or `.zshrc`:

```sh
. "${HOME}/.local/profile.d/shimmer--load-manifest.sh"
```

Or evaluate via eval stream mode:

```sh
eval "$("${HOME}/.local/profile.d/shimmer--load-manifest.sh")"
```

Verified profile scripts are sourced sequentially sorted by natural version sort
(`sort -Vf`).

### Profile Hooks and Debugging

`load-manifest.sh` supports execution hooks evaluated in isolated subshells:

- `SHIMMER_PROFILE_PRE_COMMAND`: Evaluated before each profile script.
- `SHIMMER_PROFILE_POST_COMMAND`: Evaluated after each profile script.

The hook environment provides:
- `SHIMMER_HOOK_SCRIPT`: The relative link name of the script.
- `SHIMMER_HOOK_TARGET`: The canonical path to the script.
- `SHIMMER_HOOK_STATUS`: The exit status of the script (post-hook only).
- `SHIMMER_PRE_PATH`: The prior value of `$PATH`.

Use `lib/debug/path-delta.sh` within `SHIMMER_PROFILE_POST_COMMAND` to observe `$PATH`
modifications (either directly from your checkout or deployed into a shared script directory):

```sh
export SHIMMER_PROFILE_POST_COMMAND="/path/to/shimmer/lib/debug/path-delta.sh"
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

- Files at or below `--max-cksum` (`SHIMMER_MAX_CKSUM`, default `1048576` / 1MB)
  are verified with full content checksums.
- Files exceeding `--max-cksum` (e.g. large compiled binaries in `bin/`) record
  `mtime:size:` with the checksum omitted, verifying instantly via $O(1)$
  filesystem metadata without disk read overhead.

### Anti-Laundering Security Gate

To prevent background scripts or compromised dependencies from laundering
tampered checksums, `auto-update` is strictly gated to interactive TTY sessions
(`-t 0 && -t 1`) or explicit CI runs (`SHIMMER_CI=1`). In non-interactive
contexts (cron, editor subshells, IDEs), `auto-update` safely degrades to `warn`.

### Startup Debug Profiling

Debug instrumentation is controlled via `SHIMMER_DEBUG_MODE`:

- **`timed`**: Measures per-script execution duration, outputs a single-line
  telemetry record per script (`[<duration>] [<cksum>] <relative_path>`), and
  appends an overall summary line beneath the results:
  `[<cksum_dur> cksum] [<load_dur> load] [<total_dur> total]`.
  (Legacy alias `time` accepted).
- **`paused`**: Outputs telemetry and interactively pauses between each script:
  prompts `continue paused? [Y]` on `stderr`, proceeding on Enter or `Y`/`y`.
  (Legacy alias `stutter` accepted).

## Usage Examples

Run in apply mode with default categories into `${HOME}/.local`:

```sh
./bin/shimmer
```

Apply only the `bin` category:

```sh
./bin/shimmer bin
```

Recompile the session manifest without modifying symlinks:

```sh
./bin/shimmer --mode=cksum
```

Remove all managed symlinks pointing back to this repository:

```sh
./bin/shimmer --mode=remove
```

Remove only `profile.d` symlinks:

```sh
./bin/shimmer --mode=remove profile.d
```

Specify custom source and target directories:

```sh
./shimmer/bin/shimmer --target-dir=/opt/tools bin
```

## Development & Testing

Developer workflows are managed by [mise](https://mise.jdx.dev/):

```sh
# Build standalone shimmer executable
mise run build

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

# Run containerized multi-shell verification matrix (requires Docker)
mise run ci::docker

# Run complete CI suite including container matrix
mise run ci:all
```
