# Design

## Context

See `proposal.md` for background motivation. Currently, Shimmer requires that every registered source directory conform directly to Shimmer's package layout (containing immediate subdirectories or root-level `bin/` and `profile.d/`). When integrating third-party repositories or application bundles (e.g., `/Applications/iTerm.app/Contents/Resources/utilities`), users cannot mutate the target files to insert `bin/` or `profile.d/` directories.

This design introduces a non-invasive overlay adapter mechanism: Shimmer constructs a shadow package directory within its own config tree (`${XDG_CONFIG_HOME}/shimmer/refactor/<as>/`), links selected files using pure POSIX relative symlinks, registers the overlay in `sources.list`, and applies symlinks into `${TARGET_DIR}`.

## Goals / Non-Goals

**Goals:**
- Provide `shimmer refactor` command accepting `--as <name>` (or `-a`, `as=<name>`) to define overlay package identity.
- Support `--bin` and `--profile` (with shorthands `-b` and `-p`) accepting both comma-separated and repeated options.
- Ingest directories directly when passed as arguments to `--bin` or `--profile`, processing all contained executable or script files.
- Support inline target command renaming via `FILE:alias` syntax.
- Generate purely relative symlinks from the overlay to the target files using `link__make_relative`.
- Persist the generated overlay into `${XDG_CONFIG_HOME}/shimmer/sources.list` and immediately execute `apply` reconciliation.

**Non-Goals:**
- Mutating upstream repositories, editing files in place, or running `git mv`.
- Remote downloading or Git cloning of repositories (sources must be present locally).
- Managing Windows native shortcuts.

## Decisions

### Decision 1: Storage Location in `${XDG_CONFIG_HOME}/shimmer/refactor/<as>/`

*Rationale*: Storing overlays inside the configuration directory keeps the declarative structure durable and co-located with `sources.list`. Because the overlay consists solely of lightweight relative symlinks, storage footprint is negligible.

*Alternatives considered*:
- Storing inside `${XDG_STATE_HOME}/shimmer/refactor/`: State directories are subject to cache cleanup and volatile teardown; user-curated overlays are declarative configuration and should not be wiped during state maintenance.
- In-place refactoring of upstream repos: Modifies upstream Git working trees and fails on read-only mounts.

### Decision 2: The Universal `--as` Taxonomy

*Rationale*: Borrowing the ubiquitous `AS` concept from SQL and Python (`import pandas as pd`, `SELECT col AS c`) provides an intuitive, non-jargon mental model: "Treat this source *as* `<name>`". It connects seamlessly to `as=` attributes in `sources.list` and references in `[aliases]` (`ic = iterm-utils::imgcat`).

*Alternatives considered*:
- Using `--alias`: Conflates a multi-file package source with a single shell command alias.
- Using `--prefix`: Less intuitive as a CLI verb argument when refactoring a repository.

### Decision 3: POSIX-Compliant Relative Symlinks via `link__make_relative`

*Rationale*: `ln -r` is a GNU Coreutils extension that is completely unavailable on macOS (BSD `ln`) and BusyBox. Shimmer's existing `link__make_relative` helper computes exact `../` path transitions using pure POSIX shell, guaranteeing relative symlinks across all platforms.

*Alternatives considered*:
- Absolute symlinks: Break portability if home directories or mount points are moved or backed up.
- Invoking `python` or `perl` to compute relative paths: Introduces heavy external dependencies contrary to Shimmer's lightweight shell philosophy.

### Decision 4: Dual Option Parsing (Comma-Separated & Repeated)

*Rationale*: To comply with POSIX.1-2024 Utility Syntax Guideline 8 while offering flexible shell ergonomics, Shimmer supports both comma-separated values (`--bin f1,f2`) and repeated flags (`--bin f1 --bin f2`). In addition, passing a directory directly (e.g. `--bin /path/to/utilities`) ingests all valid files within that directory.

*Alternatives considered*:
- Variadic space-separated flags (`--bin f1 f2`): Breaks standard POSIX option parsing in `getoptions` and POSIX `getopt`.

## Risks / Trade-offs

- **[Risk] Upstream target files deleted or moved after overlay creation** → *Mitigation*: The broken overlay symlinks will fail `test -f` during Shimmer's `apply` traversal, resulting in clean removal or warnings without corrupting `${TARGET_DIR}`.
- **[Risk] Non-executable files passed to `--bin`** → *Mitigation*: Shimmer inspects `test -x "${real_file}"` and emits an informative diagnostic warning if a file placed in `bin/` lacks executable bits.
- **[Risk] Naming collisions across multiple refactored sources** → *Mitigation*: Each refactored source must have a distinct `--as` name; Shimmer warns if an existing overlay with the same name is about to be overwritten without an explicit update flag.
