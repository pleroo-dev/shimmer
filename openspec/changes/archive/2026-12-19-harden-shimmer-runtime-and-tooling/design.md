# Design

## Context

See [proposal.md](proposal.md). `lib/link.sh` currently discovers links, prunes, then installs. The target lock in `lib/lock.sh` is keyed by the raw target path, although the registry and manifest can be shared by unrelated targets. The standalone CLI and `profile.d/load-manifest.sh` each write the manifest today. Both must remain usable without depending on the source checkout.

## Goals / Non-Goals

**Goals:** Validate a complete link plan before mutation; make concurrent writes predictable; retain POSIX shell portability and existing naming, installation, and loader entry points.

**Non-goals:** Rollback across filesystem operations after a valid preflight, a new link ownership database, automatic per-target state, or a cryptographic trust guarantee.

## Decisions

### Plan before changing links

Normalize the target once, resolving symlinked parents even for a not-yet-created target. Compute final names using current collision and prefix rules, and use one map keyed by destination to validate both candidate collisions and occupied paths. Only then prune and install. Reuse one-hop link resolution from the link and manifest modules. Apply the same preflight to `dir` and refactor reconciliation; `dir rm` must not unlink before it plans. Carry known source roots through removals so a root's old links can still be recognized during the transaction.

Use a configured source or an exact link-and-target match from a verified prior manifest for the same target as ownership evidence. Bind new snapshots to their canonical target so a shared manifest cannot confer ownership in another target. A legacy relative `link_path` alone is not evidence of that binding. A missing source or omitted arbitrary category with no evidence of ownership is grounds for preservation, not a guess. This avoids inventing fallback names or tracking every category in new persistent state.

### Lock the resources that writers share

Resolve resource identities before dispatch, then take locks in a fixed order and release acquired locks on every exit path. Use the same resource-specific lock for the registry, target, overlay state where mutated, and manifest regardless of the invocation's other paths. Keep lock coordination near each canonical resource so CLI and loader can find the same manifest lock even with different state-directory settings. Account for config and legacy fallback during registry selection rather than locking only a spelling chosen before the command reads mutable state.

Use exclusive file creation with POSIX shell noclobber to serialize lock metadata transitions: acquisition, dead-owner reclamation, and release all pass through the same short-lived per-resource guard. Concurrent `mkdir` calls against the same path both returned success on the development VM; the exclusive file creation check did not reproduce that result. Validate owner identity while holding the guard and never remove a newly acquired successor. Do not automatically reclaim an unknown owner or an abandoned transition guard; report its location and require offline recovery after verifying writers are stopped. A guard interruption may delay writes but cannot permit concurrent writers. This avoids requiring platform-specific file-lock utilities.

### Use one verified manifest snapshot

Keep `manifest.tsv` as the public path and preserve the TSV rows. Put a version and checksum header above the payload and checksum the exact payload bytes, including the canonical target binding. Build in a private temporary file on the same filesystem, validate it, and rename it over the previous snapshot. The loader verifies and parses one privately captured version, not separate opens of a changing pathname. It recognizes the legacy header explicitly and checks the legacy sidecar only in that case. Do not maintain two representations in parallel.

Authorized auto-update obtains the same manifest writer lock and verifies the current snapshot still matches the one on which its edits were based; on conflict it warns and retains the newer snapshot. Release the lock before sourcing profiles or invoking hooks. CLI and loader are independent entry points, so their on-disk format and lock protocol need cross-entry-point tests even if they cannot share shell code at runtime.

A legacy pair has no reliable target binding. If the loader migrates it, publish an explicitly unbound snapshot that can be verified and used for startup but not as link ownership evidence. The next CLI publication binds the snapshot to its canonical target.

### Preserve startup and registry interfaces

Separate verification results from sourcing eligibility so a missing script never enters the startup queue. Use one POSIX shell word-quoting routine when emitting paths, hook arguments, and hook command strings; evaluation of the hook itself remains intentional. Keep direct sourcing and eval output covered by the same behavior tests.

Use one registry parse model for config and legacy paths, retaining enough original document structure to preserve aliases, comments, and unrelated entries on mutation. Keep existing separators outside quoted values and write values so commas or spaces in a path are not mistaken for delimiters. Reject values that cannot be represented before making changes. Validate a whole batch before rewriting, and publish the validated registry once under its writer lock. For refactor, preserve whether a category option was supplied instead of inferring it from directory contents.

### Format sources, not the bundle

Keep parser generation and module order intact and make the shell bundle a deterministic join with fixed separators. Use a fresh output path or a temporary checkout for the drift comparison, so verification cannot silently change the tracked file. Repair hosted OpenSpec installation and point the Docker tasks at the existing case-correct file and runner, forwarding the custom pattern as one argument.

## Risks / Trade-offs

- **Lock interruption:** A killed process can leave a guard for manual recovery. Report the resource and lock path; do not recommend removing locks while writers may still run.
- **Concurrent external changes:** Preflight protects against conflicts visible to Shimmer and its cooperative writers, not arbitrary edits during installation. Revalidate ownership immediately before a destructive operation and avoid force-replacing an unexpected destination.
- **Startup cost:** Checksum-bearing files are read on every startup. Keep the existing threshold and metadata-only fast path rather than weakening checks for small files.
- **Legacy pairs:** An old writer may republish a mismatched pair or bypass new locks. Legacy reads verify the captured data and fail closed; mixed-version concurrent writers are unsupported.

## Migration Plan

Deploy the upgraded loader before the first write by the upgraded CLI or an upgraded loader in auto-update mode. Read existing pairs in place; the first successful publication writes the new format. A leftover sidecar is ignored by upgraded readers once a new snapshot is present and is not maintained. To roll back to an older loader, restore or regenerate a valid legacy pair before enabling it. Update the README, website, and help accordingly.

Before syncing the new deltas, incorporate or reconcile `ponytail-audit-0` first so its descriptions of the old sidecar and pruning rules cannot override this change. Do not replay the two older deltas over reconciled specs.
