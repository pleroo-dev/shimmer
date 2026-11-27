# Proposal

## Why

Developers frequently possess existing, unstructured repositories, personal dotfiles, or application resource bundles (such as `/Applications/iTerm.app/Contents/Resources/utilities`) containing loose scripts and binaries without Shimmer's expected `bin/` and `profile.d/` directory layout. Directly restructuring third-party repositories is unacceptable because it mutates upstream Git working trees, risks local diff conflicts during upstream pulls, and is impossible on read-only application bundles.

Introducing a non-invasive refactor overlay capability allows users to adapt any external repository or directory into Shimmer by creating a lightweight shadow overlay under `${XDG_CONFIG_HOME}/shimmer/refactor/<as>/` with pure POSIX relative symlinks, standardizing the universal `--as` namespace identity across CLI and configuration, and automatically registering the refactored overlay into `sources.list`.

## What Changes

- Add `shimmer refactor` command supporting `--as <name>` (with shorthands `-a <name>` and `as=<name>`) to define the namespace identity of the refactored package.
- Generate a non-invasive relative symlink overlay tree under `${XDG_CONFIG_HOME:-${HOME}/.config}/shimmer/refactor/<as>/` with standard `bin/` and `profile.d/` subdirectories, leaving third-party source files completely untouched.
- Support `--bin` and `--profile` category options accepting comma-separated lists (`--bin f1,f2`) and repeated flags (`--bin f1 --bin f2`).
- Support direct directory ingestion (e.g. `--bin /path/to/utilities`) to automatically discover and link all executable files within a directory without requiring shell globs.
- Support inline per-file command renaming using `FILE:alias` syntax (e.g. `--bin ./deploy-tool.sh:deploy`).
- Ensure all overlay symlinks are strictly relative using Shimmer's portable `link__make_relative` calculation, ensuring 100% POSIX portability without relying on non-standard `ln -r`.
- Automatically register generated overlays in `${XDG_CONFIG_HOME}/shimmer/sources.list` (`path=... as=<as>`) and trigger `shimmer apply` for immediate availability in `${TARGET_DIR}`.
- Update option precedence in `symlink-distribution` to recognize `refactor` as a leading operational verb.

## Capabilities

### New Capabilities

- `source-refactor`: Manages non-invasive source refactoring and overlay generation under `${XDG_CONFIG_HOME}/shimmer/refactor/<as>/`, supporting `--as` source identification, direct file and directory ingestion for `bin` and `profile.d`, inline command renaming, and automated reconciliation into Shimmer sources.

### Modified Capabilities

- `symlink-distribution`: Updates strict option precedence and leading positional mode parsing to recognize `refactor` as an operational mode.

## Impact

- **Affected code**: `lib/refactor.sh` (new module), `lib/opts.sh`, `lib/link.sh`, `scripts/build.sh`, `README.md`.
- **Configuration**: Creates and populates `${XDG_CONFIG_HOME:-~/.config}/shimmer/refactor/<as>/` and updates `sources.list`.
- **Dependencies**: Pure POSIX utilities (`test`, `mkdir`, `ln -s`, `realpath`). Zero non-standard external dependencies.
