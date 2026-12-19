# Proposal

## Why

Currently, `link__apply` drops source `sequence` values when naming `profile.d` symlinks and `source__read` leaves unconfigured `[sources]` prefixes empty (`-`), causing `profile.d` symlinks to link as `{package}--{basename}` instead of reflecting sequence ordering and source prefixes—so `sequence=` has no effect on shell startup load order. In addition, renaming or re-sequencing existing symlinks leaves prior symlink names unpruned on disk, creating duplicate load risks when multiple `profile.d` links resolve to the same target script.

## What Changes

- **BREAKING**: Format `profile.d` symlinks using the uniform containment template `{padded_seq}--{prefix}--{package}--{basename}`, dynamically zero-padding `{padded_seq}` to `max(2, digits(max_sequence))` (`%02d` minimum, widening to `%03d`+ when any active source sequence has 3+ digits).
- Omit the redundant `{package}` segment when `profile.d` files reside directly under a source root with no `<package>` subdirectory (including self-hosted packages and `shimmer refactor --as=<name>` overlays), formatting as `{padded_seq}--{prefix}--{basename}`.
- Explicitly exempt `load-manifest.sh` from sequence and custom prefix formatting so it always links as `shimmer--load-manifest.sh` for stable shell startup sourcing.
- Default omitted source `prefix` values to `<parent>-<source_basename>` derived from canonical `realpath` (falling back to `<source_basename>` when parent is `/`) across `[sources]`, legacy flat `sources.list`, and `--source-dir` fallback, while distinguishing explicit `prefix=`/`as=` overrides (`_source_custom=1`) so unique `bin` commands remain bare `${basename}` unless explicitly prefixed or colliding.
- Update `link__apply` orphan pruning to remove any owned symlink whose `(link_name, real_target)` pair is not in the newly generated link set, ensuring upgrades and `sequence=`/`prefix=` edits prune superseded symlink names.
- Update `manifest__compile` to evaluate `profile.d` symlinks in `sort -Vf` order on `link_path`, emit a warning via `log__warn` when multiple links resolve to the same canonical `real_path`, and skip recording duplicate targets in `manifest.tsv`, paired with a seen-target guard in `profile.d/load-manifest.sh`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `source-management`: Defaults omitted `prefix` attributes to `<parent>-<source_basename>` from canonical `realpath` (falling back to `<source_basename>` at `/`) across declarative `[sources]`, legacy flat `sources.list`, and single-directory fallbacks, while preserving explicit `prefix=`/`as=` override tracking.
- `symlink-distribution`: Updates `profile.d` symlink naming to `{padded_seq}--{prefix}--{package}--{basename}` (and `{padded_seq}--{prefix}--{basename}` for root-level sources), exempts `shimmer--load-manifest.sh`, gates unconditional `bin` source prefixing on explicit custom prefixes, and prunes superseded owned symlink names on `apply`.
- `runtime-integrity`: Adds `sort -Vf` ordering and canonical `real_path` duplicate detection, warning logging, and skipping during `manifest.tsv` compilation alongside a runtime duplicate-target guard in `load-manifest.sh`.

## Impact

- **Affected code**: `lib/source.sh`, `lib/link.sh`, `lib/manifest.sh`, `profile.d/load-manifest.sh`, `bin/shimmer` (bundled build output), `README.md`.
- **Tests**: Unit tests (`test/unit/lib/source.bats`, `test/unit/lib/link.bats`, `test/unit/lib/manifest.bats`) and integration tests (`test/integration/01_cli_modes.bats`, `test/integration/04_manifest_loader.bats`, `test/integration/sources.bats`, `test/integration/refactor_overlay.bats`).
- **Compatibility**: Existing `profile.d/{package}--{basename}` symlinks owned by configured sources are automatically pruned and replaced with `{padded_seq}--{prefix}--{package}--{basename}` upon running `shimmer` (`apply`), while `shimmer--load-manifest.sh` remains unchanged.
