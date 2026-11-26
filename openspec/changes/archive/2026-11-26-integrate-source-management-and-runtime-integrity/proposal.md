# Proposal

## Why

Currently, package source resolution requires running from within a specific package repository or passing directories manually, and package candidates are discovered from a single implicit `SOURCE_DIR`. To support multi-repository environments, package sources must be persistently configured, sequenced, and optionally namespaced without duplicating source links. Furthermore, session startup integrity lacks header identification, deterministic natural version sorting for profile scripts, shell evaluation stream output, and runtime path diff observability.

Integrating persistent source management and runtime integrity enhancements from `RLC-PDT-200912` provides a declarative sources configuration file (`sources.list`), dedicated directory management subcommands (`shimmer dir add`, `shimmer dir rm`), top-level candidate and source listing (`shimmer list`), multi-source traversal in sequence order, and enhanced profile loading with eval streaming and telemetry hooks.

## What Changes

- Add persistent declarative source configuration in `${XDG_CONFIG_HOME:-${HOME}/.config}/shimmer/sources.list` (falling back to `${STATE_DIR}/shimmer/sources.list`) supporting `[sources]` and `[aliases]` sections, `path=`, `sequence=`, and `prefix=` attributes.
- Add `shimmer dir add` (alias `dir a`) and `shimmer dir rm` (aliases `dir remove`, `dir r`) for adding and removing source roots with automatic symlink reconciliation.
- Standardize `shimmer list` (and aliases `ls`, `l`, along with `dir list`) to display configured source roots and discovered package candidates.
- **BREAKING**: Reject bare positional directory arguments (e.g., `shimmer /path/to/pkgs`), directing users toward `shimmer dir add <path>`.
- Support multi-source traversal during `apply` and `cksum`, processing all configured sources ordered by `sequence` with resilient warnings on unmounted or missing directories.
- Support package prefixing (`prefix=<string>`) resulting in namespaced links (`${prefix}--${pkg}--${basename}`).
- Update `manifest.tsv` to begin with a commented header row: `#type\treal_path\tspec_data\tlink_path`.
- Enforce natural version sorting (`sort -Vf`) on recorded `link_path` for profile script execution.
- Add session initialization eval stream mode (`SHIMMER_OUTPUT=eval` or invoked directly) emitting `. "$real_path"` commands in sorted order for shell startup evaluation.
- Isolate pre-hook and post-hook execution (`SHIMMER_PROFILE_PRE_COMMAND`, `SHIMMER_PROFILE_POST_COMMAND`) inside subshells with runtime context variables.
- Add `lib/debug/path-delta.sh` to analyze and emit compact `~PATH` summaries reporting added, removed, and reordered `$PATH` entries.
- Ensure strict session teardown in `load-manifest.sh` unsetting internal `_shimmer_*` functions and scratch variables.

## Capabilities

### New Capabilities

- `source-management`: Manages persistent package source directories in `sources.list`, supporting directory addition, removal, and listing with canonical path resolution and automated symlink reconciliation.

### Modified Capabilities

- `runtime-integrity`: Adds manifest header row, natural version sort (`sort -Vf`), session initialization eval output stream (`SHIMMER_OUTPUT=eval`), environment encapsulation and teardown, isolated profile pre/post hooks, and path delta observability utility (`lib/debug/path-delta.sh`).
- `symlink-distribution`: Updates option precedence to reject bare positional directory arguments with guidance toward `shimmer dir add`, adds multi-source directory traversal across configured sources in sequence order with prefix formatting, and integrates `list` (and aliases `ls`, `l`) as top-level candidate and source listing.

## Impact

- **Affected code**: `lib/source.sh` (new), `lib/opts.sh`, `lib/link.sh`, `lib/manifest.sh`, `profile.d/load-manifest.sh`, `lib/debug/path-delta.sh` (new), `scripts/build.sh`.
- **Breaking changes**: Invoking `shimmer` with bare positional directories is no longer interpreted as a transient source directory; it emits an error directing users to `shimmer dir add`.
- **Configuration**: Uses `${XDG_CONFIG_HOME:-${HOME}/.config}/shimmer/sources.list` or fallback `${STATE_DIR}/shimmer/sources.list`.
- **Dependencies**: Pure POSIX utilities (`sort -Vf`, `sed`, `awk`, `realpath`).
