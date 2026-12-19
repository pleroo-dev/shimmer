# Proposal

## Why

Shimmer can overwrite or remove unrelated target entries, leave shared state inconsistent, and mis-handle startup inputs. The audit also found that the standalone build depends on the local formatter and that hosted CI and the Docker tasks have broken entry points.

## What Changes

- Preflight the complete link plan before changing the target; reject unresolved name collisions and preserve entries whose ownership cannot be shown.
- Serialize writes to shared resources, including across different targets, and publish complete manifest snapshots atomically.
- **BREAKING:** New writers publish a versioned `manifest.tsv` with an embedded checksum rather than maintaining `manifest.cksum`. Upgraded readers still accept existing TSV/sidecar pairs. Older loaders and fixed-path sidecar consumers must upgrade before the first new write.
- Verify recorded content checksums, handle missing startup files according to mode without sourcing them, and preserve literal values in eval-stream output.
- Validate source-registration batches before saving, use one registry parser, and distinguish an omitted refactor category from an explicitly empty one.
- Format source files before bundling, keep the standalone executable tracked, detect generated drift in CI, and repair the OpenSpec and Docker task entry points.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `symlink-distribution`: Target normalization, collision preflight, ownership checks, process locking, and empty refactor overlays.
- `runtime-integrity`: Single-file snapshot publication, legacy reads, startup verification, and eval-stream compatibility.
- `source-management`: Batch validation and consistent registry parsing and mutation.
- `developer-tooling`: Deterministic bundling, source formatting, CI drift detection, and Docker matrix entry points.

## Impact

The CLI, standalone startup loader, generated executable, user documentation, and developer verification tasks change. `ponytail-audit-0` remains a documentation-only reconciliation record; integrate its overlapping requirements before syncing this change's deltas. Automatic per-target manifest isolation and a new ownership database are out of scope.
