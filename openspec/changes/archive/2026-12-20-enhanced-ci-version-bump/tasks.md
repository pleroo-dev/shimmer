# Tasks

## 1. Isolate version calculation tests

- [x] 1.1 Use the existing disposable Git fixture for the same-month non-breaking test and isolate other arithmetic cases from caller history. Verify `test/unit/scripts/next-version.bats` passes when the surrounding checkout contains `v1.202612.0` and a later `feat!` commit.
- [x] 1.2 Expose the selected base tag and allow calculation through a supplied mainline ref without changing existing defaults. Test that a breaking commit only on the candidate branch does not influence the result and that the existing default behavior still passes.

## 2. Add the read-only local preflight

- [x] 2.1 Implement `mise run release:check` with the shared calculator and `scripts/build.sh --check`. Add fixture tests for a matching candidate, each artifact or title mismatch, incomplete history and explicit baseline intent, and a forced breaking bump. Assert that the preflight leaves the checkout and refs unchanged.
- [x] 2.2 Document the exact local command, how to refresh the mainline and tags, and how to stage the files that were checked in `CONTRIBUTING.md`. Run the documented command against a prepared fixture and lint the document.

## 3. Wire the check into Release PR CI

- [x] 3.1 Record the preparation override in generated Release PR metadata and run the shared check in release-specific CI with full history, the actual title, and the target base commit. Verify that a generated release passes, a stale version or invalid metadata fails, a title edit reruns validation, and an ordinary PR from `release/next` does not enter the release check. Verify the existing publication gate is unchanged.

## 4. Verify the end-to-end release path

- [x] 4.1 Rehearse preparation and preflight with the tagged breaking history in a disposable checkout, without opening a PR or publishing. Verify the generated title, version, bundle, and changelog agree on `v2.202612.0` for December 2026, and run `mise run ci:all` to cover the local suite and multi-shell matrix.
