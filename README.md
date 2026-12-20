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

## Installation

### From a GitHub Release

Download `bin/shimmer`, `profile.d/load-manifest.sh`, and `SHA256SUMS` from the
[latest release](https://github.com/pleroo-dev/shimmer/releases/latest), verify
their checksums, and place them in your target prefix:

```sh
sha256sum -c SHA256SUMS
install -m 0755 bin/shimmer "${HOME}/.local/bin/shimmer"
install -m 0644 profile.d/load-manifest.sh "${HOME}/.local/profile.d/shimmer--load-manifest.sh"
```

### From Git (Self-Hosting)

Clone the repository and register it so `shimmer` links both itself and the
startup loader into `${HOME}/.local`:

```sh
git clone https://github.com/pleroo-dev/shimmer.git
./shimmer/bin/shimmer dir add ./shimmer
```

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
Quote registry values containing spaces, commas, or `#`, for example
`path="/work/tools,old"`. `shimmer dir add` writes those quotes automatically.
It validates the entire batch before modifying the registry. Double quotes,
tabs, and line breaks cannot be stored inside a value.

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
    as `${prefix}--${pkg}--${basename}` for package sources. Root overlays
    use the bare `${basename}` unless a collision requires a fallback.
  - If a duplicate command name is provided by multiple packages, `shimmer`
    falls back to creating namespaced links (`${pkg}--${basename}`) for all
    instances and issues a conflict warning to `stderr`.

### External File Coexistence

When an item already exists at the destination path and does not point into the
source repository (such as an external executable or external symlink):

- `shimmer` preserves the existing file or symlink unmodified.
- For a bare binary name, the incoming package source uses the fallback
  `${pkg}--${basename}` if that name is available.
- An informative warning is emitted to `stderr`.

If the fallback is occupied by an unmanaged item, or two packages still map to
the same final name, Shimmer reports the conflict before changing any links.
Use distinct `prefix=` values for registered sources when their package names
overlap. Shimmer leaves unrelated dangling symlinks alone: a missing target
does not by itself make a link safe to remove.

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
| `--max-cksum=<bytes>` | `1048576` | Maximum file size for recording a content checksum (1 MiB by default). |
| `-a, --as=<name>` | Auto | Overlay namespace identity for `refactor` mode. |
| `-b, --bin=<files>` | None | Binary files or directories to link into overlay `bin/`. |
| `-p, --profile=<files>` | None | Profile scripts or directories to link into overlay `profile.d/`. |
| `-V, --version` | Bundled | Display `shimmer` release version (`VERSION`) and exit. |
| `-h, --help` | — | Display usage documentation and exit. |

Release versions follow SemVer 2.0-compatible Contract+CalVer
(`v<CONTRACT>.<YYYYMM>.<N>`), tracked in `VERSION`, embedded deterministically
into `bin/shimmer`, and summarized in [CHANGELOG.md](CHANGELOG.md).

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
  Passing an empty directory clears that overlay category; omitting the option
  keeps the category unchanged.
- **Inline Renaming**: Using `FILE:alias` syntax links the command under the custom alias name.
- **Pure Relative Symlinks**: Links within the overlay use POSIX relative symlinks computed via `link__make_relative` (no non-standard `ln -r`).
- **Automatic Registration**: The overlay is committed to `sources.list` (`path=... as=<as>`) and reconciled immediately (linking root binaries as `<cmd>` and profile scripts as `<padded_seq>--<as>--<script>`).

### Environment Variables

- `SHIMMER_MODE`: Default operation mode (`apply`, `remove`, `cksum`, or `list`).
- `SHIMMER_TARGET`: Primary destination prefix override (fallbacks:
  `LOCAL_PREFIX`, `TARGET_DIR`).
- `SHIMMER_CATEGORIES`: Default categories (fallback `SHIMMER_SUBDIRS`).
- `SHIMMER_SOURCE_DIR`: Source repository root override.
- `SHIMMER_MAX_CKSUM`: Maximum size threshold for content checksumming.

## Process Locking

Shimmer locks the target, registry, overlay, and manifest resources it uses.
Different targets still coordinate if they share a registry or manifest.
Locks are released on exit or handled termination; a lock with a verified
dead owner can be reclaimed. If Shimmer reports an unknown owner or abandoned
transition guard, stop all Shimmer writers, including startup auto-updates,
before removing the specific lock or guard named in the diagnostic.

## Session Startup Manifest & Integrity Checks

`shimmer` compiles a standalone session manifest at
`${SHIMMER_MANIFEST_DIR:-${XDG_STATE_HOME:-~/.local/state}/shimmer}/manifest.tsv`
with an embedded checksum upon `apply` or `cksum`. Instead of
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

**Upgrading:** Deploy the upgraded loader before the first write by an upgraded
CLI or loader in `auto-update` mode. The new loader reads existing
`manifest.tsv`/`manifest.cksum` pairs, but new snapshots no longer update the
sidecar. To roll back to an older loader, restore or regenerate a valid legacy
pair before enabling it.

### Use a separate manifest for a custom install

Changing `--target-dir` changes where links are installed, not where the
manifest is written. To keep a custom install from overwriting the default
install's manifest, give it a separate `SHIMMER_MANIFEST_DIR`:

```sh
SHIMMER_MANIFEST_DIR="${HOME}/.local/state/shimmer-dev" \
  ./bin/shimmer --target-dir="${HOME}/.local-shimmer-dev"
```

In the startup file for that install, point the loader at the same manifest
directory. This example assumes the install includes Shimmer's loader:

```sh
export SHIMMER_MANIFEST_DIR="${HOME}/.local/state/shimmer-dev"
. "${HOME}/.local-shimmer-dev/profile.d/shimmer--load-manifest.sh"
```

The source registry is separate: use a different `XDG_CONFIG_HOME` as well if
you want a separate `sources.list`. The CLI's `--state-dir` option doesn't
configure the startup loader; set `SHIMMER_MANIFEST_DIR` on both sides when
using a non-default manifest location.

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

`manifest.tsv` records modification time, size, and an optional content checksum
(`mtime:size:[checksum]`). When compiling the manifest, Shimmer records a
non-cryptographic `cksum` for files at or below `--max-cksum`
(`SHIMMER_MAX_CKSUM`, 1 MiB by default). Files above the threshold record only
modification time and size. Set the threshold to `0` to omit all content
checksums when compiling.

At startup, the loader recomputes every recorded content checksum, even when
modification time and size are unchanged. Entries without a checksum still use
metadata only. Missing profiles are never sourced or written back with an empty
signature.

### Anti-Laundering Security Gate

`auto-update` requires an interactive shell with terminal input and output,
or an explicit `SHIMMER_CI=1` opt-in. Otherwise it falls back to `warn`.
The CI flag permits updates in non-interactive runs; it does not authenticate
the runner. Updating requires a writable manifest and directory, plus a writable
sidecar when migrating a legacy pair.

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
