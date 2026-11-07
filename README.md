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
| `--mode=<apply\|remove>` | `apply` | Action mode (Env: `SHIMMER_MODE`). |
| `--source-dir=<path>` | Auto | Source repository root. |
| `--target-dir=<path>` | `${HOME}/.local` | Destination prefix root. |
| `--state-dir=<path>` | `${HOME}/.local/state` | Directory for lock files. |

### Environment Variables

- `SHIMMER_MODE`: Default operation mode (`apply` or `remove`).
- `SHIMMER_TARGET`: Primary destination prefix override.
- `SHIMMER_CATEGORIES`: Default categories (fallback `SHIMMER_SUBDIRS`).
- `SHIMMER_SOURCE_DIR`: Source repository root override.

## Process Locking

To prevent race conditions during concurrent runs, `shimmer` acquires an atomic
lock file at `${state_dir}/shimmer-<HASH>.lock` (using POSIX `cksum` on the
source directory). The lock is automatically released on exit or termination
signals (`INT`, `TERM`, `HUP`). Stale locks from dead processes are
automatically reclaimed.

## Usage Examples

Run in apply mode with default categories into `${HOME}/.local`:

```sh
./shimmer/bin/shimmer
```

Apply only the `bin` category:

```sh
./shimmer/bin/shimmer bin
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
```
