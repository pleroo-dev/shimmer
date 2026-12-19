# Proposal

## Why

The audit found stale public examples, overstated integrity claims, and a gap between the main OpenSpec specs and two completed changes. Aligning those references will let users configure isolated installs and future audits distinguish documented behavior from known implementation gaps.

## What Changes

- Explain in the README how to use a distinct `SHIMMER_MANIFEST_DIR` for a custom install and configure its startup loader to read the same directory.
- Update the docs-site tutorial to isolate the source registry and manifest as well as the target, and teach the current command syntax and profile naming. Correct the site's checksum and CI auto-update descriptions.
- Reconcile the main specs with the relevant `adjust-links` and `harden-stat-binary-detection` requirements, without duplicating or reversing them.
- Keep code, generated executables, runtime behavior, manifest formats, and repair of audit findings out of scope.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `source-management`: Record the canonical-path-derived default namespace and preserve the distinction between inferred and explicit prefixes.
- `symlink-distribution`: Bring profile naming, source prefix behavior, and superseded managed-link pruning into the main contract.
- `runtime-integrity`: Reconcile manifest ordering, deduplication, and portable metadata requirements; describe matching writer and loader manifest selection for custom installs.

## Impact

- User documentation: `README.md` and `docs/index.html`.
- Canonical contracts: `openspec/specs/{source-management,symlink-distribution,runtime-integrity}/spec.md`.
- No runtime, dependency, CLI, or file-format changes. Existing safety promises remain in force.
