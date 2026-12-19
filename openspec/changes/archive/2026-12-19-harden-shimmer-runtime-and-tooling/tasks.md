# Tasks

## 1. Make link reconciliation non-destructive

- [x] 1.1 Normalize targets and share one-hop resolution across linking and manifest compilation. Extend integration coverage to a non-existing relative target and a symlinked parent; assert that the generated links resolve correctly.
- [x] 1.2 Separate link planning from pruning and installation. Validate final destinations and reject category paths that would redirect writes outside the target. Cover an occupied fallback, equal package names across distinct roots, and the continued success of the existing free-fallback case.
- [x] 1.3 Preserve unknown links and prune only owned obsolete ones. Cover an unrelated dangling symlink, managed rename, and unrelated entries left unchanged when planning fails. Document how to resolve collisions with `prefix=` and when Shimmer leaves stale-looking links alone.

## 2. Restore reliable builds and CI

- [x] 2.1 Format maintained source inputs, remove formatter-dependent bundling, and regenerate `bin/shimmer`. Build the same inputs with and without `shfmt` on `PATH` and compare bytes, executable mode, and interpreter header.
- [x] 2.2 Correct hosted OpenSpec installation and add a checked-in bundle comparison before rebuild-dependent tests. Confirm that deliberate drift fails without altering the tracked executable and a clean bundle passes; document the contributor regeneration command.
- [x] 2.3 Fix the case-sensitive Dockerfile references and wire default and custom pattern routing through the existing runner. Verify both Dockerfile paths resolve and exercise the default and `--match` paths, including a filter passed as one argument.

## 3. Fix writer coordination and manifest publication

- [x] 3.1 Lock by canonical resource, cover registry fallback and overlay writers, and make stale takeover exclusive. Extend `03_locking.bats` with canonical target aliases, different targets sharing state, incomplete owner publication, and concurrent stale-lock contenders. Document manual recovery for unverifiable locks.
- [x] 3.2 Have CLI and loader publish versioned snapshots atomically and have readers verify and parse the same captured bytes. Test a valid legacy pair, refusal to auto-update an unwritable legacy sidecar, a new manifest with a stale sidecar, tampering, interrupted publication, and both writer paths contending for the same manifest. Verify that an auto-update based on an older snapshot cannot replace a newer one.
- [x] 3.3 Use verified, target-bound prior manifest entries as link ownership evidence. Verify that pruning works within the recorded target and that a different or unbound legacy target cannot authorize it. Update the README, website, and help with the one-file format, deployment order, and rollback procedure.

## 4. Fix loader verification and output

- [x] 4.1 Always recompute recorded checksums and keep metadata-only entries metadata-only. Add a same-size, same-mtime regression and verify the configured integrity modes still handle mismatches. Update the published checksum explanation.
- [x] 4.2 Keep missing profiles out of the execution queue without replacing their saved signatures. Test that a missing profile does not prevent a later eligible script from loading in `warn` or authorized `auto-update`, and that `halt` still fails.
- [x] 4.3 Preserve literal paths and hook values in eval output. Test quoted filenames, hook parity with direct sourcing, and loader return/status behavior under POSIX shells.

## 5. Fix registry batches and empty overlays

- [x] 5.1 Share registry parsing and exact canonical matching across reads, adds, and removals. Write a validated batch in one replacement. Extend `sources.bats` to cover a valid path followed by an invalid one, sibling path prefixes, and comma-containing path round-trips; document any registry quoting rules exposed to users.
- [x] 5.2 Plan `dir rm` and refactor reconciliation before changing destination links. Distinguish supplied empty directories from omitted categories. Extend overlay tests to cover pruning an explicitly empty category while leaving omitted categories and unrelated links intact; document the distinction.

## 6. Check integration

- [x] 6.1 Run `mise run ci` and the runtime tests with Bash and Dash. Check the interaction between an independent startup reader, a CLI writer, and custom-target isolation; compare the rebuilt executable against the version to be shipped.

## Workflow follow-up

- Reconcile `ponytail-audit-0` into the baseline before syncing this change's deltas. Update its explicit manifest directory selection requirement to make sidecar selection legacy-read-only. Do not sync older overlapping deltas over the revised behavior.
