# Tasks

## 1. Default Source Prefix Resolution

- [x] 1.1 Implement `<parent>-<source_basename>` default prefix derivation from canonical `realpath` (falling back to `<source_basename>` when parent is `/`) in `lib/source.sh` across `[sources]` and legacy flat `sources.list` while preserving `_source_custom` (`0` vs `1`), and verify `shellcheck -s sh lib/source.sh` passes.
- [x] 1.2 Update `_link__get_sources` and `link__list` in `lib/link.sh` so single-directory fallback sources compute the same `<parent>-<source_basename>` default with `_source_custom=0` and `list` displays the resolved prefix, and verify unit tests in `test/unit/lib/source.bats` pass for defaulted, root-child (`/opt`), and explicit `prefix=`/`as=` entries.
- [x] 1.3 Document `<parent>-<source_basename>` default source prefix behavior in `README.md` and verify `mise run lint:md` passes.

## 2. Containment-Ordered `profile.d` Linking and Superseded Link Pruning

- [x] 2.1 Update `link__apply` in `lib/link.sh` to carry `_source_seq`, `_source_custom`, and `_is_root` into candidate records, compute dynamic sequence padding `max(2, digits(max_seq))`, format `profile.d` links as `{padded_seq}--{prefix}--{package}--{basename}` (or `{padded_seq}--{prefix}--{basename}` when `_is_root=1`), exempt `load-manifest.sh` as `shimmer--load-manifest.sh`, and gate unconditional `bin` source prefixing on `_source_custom=1`, verifying `shellcheck -s sh lib/link.sh` passes.
- [x] 2.2 Update `link__apply` pruning in `lib/link.sh` to compute the full desired `(link_name, target_file)` set prior to mutating target directories and remove owned symlinks whose link name or target is superseded, verifying unit tests in `test/unit/lib/link.bats` cover 2-digit and 3-digit padding, root-level package omission, loader exemption, bare `bin` preservation under default prefixes, and superseded link pruning when `sequence` or `prefix` changes.
- [x] 2.3 Update `profile.d` naming rules and `refactor` overlay examples in `README.md` to reflect `{padded_seq}--{prefix}--{package}--{basename}` and `{padded_seq}--{prefix}--{basename}`, verifying with `mise run lint:md`.

## 3. Duplicate `profile.d` Target Detection and Skipping

- [x] 3.1 Update `manifest__compile` in `lib/manifest.sh` to sort `profile.d` symlinks with `sort -Vf` (fallback `sort -f`) on `link_path`, emit `log__warn` when a subsequent symlink resolves to an already-recorded canonical `real_path`, and skip writing duplicate `P` entries to `manifest.tsv`, verifying unit tests in `test/unit/lib/manifest.bats` cover version-sorted duplicate skipping and warning output.
- [x] 3.2 Add a seen-target guard (`_shimmer_seen_targets`, cleaned up on session teardown) in `profile.d/load-manifest.sh` so duplicate `P` manifest entries cannot source the same canonical script twice in one pass, and verify `shellcheck -s sh lib/manifest.sh profile.d/load-manifest.sh` passes.

## 4. Bundled Build and End-to-End Integration Verification

- [x] 4.1 Rebuild `bin/shimmer` via `mise run build` and update integration test suites (`test/integration/01_cli_modes.bats`, `test/integration/04_manifest_loader.bats`, `test/integration/sources.bats`, `test/integration/refactor_overlay.bats`) to verify end-to-end sequence-ordered startup execution, upgrade link pruning, refactor overlay naming, and duplicate target skipping via `mise run test`.
- [x] 4.2 Run full CI verification (`mise run ci`) to confirm `shfmt`, `shellcheck`, `markdownlint-cli2`, Bats unit/integration suites, and `openspec validate` all pass with zero warnings or errors.
