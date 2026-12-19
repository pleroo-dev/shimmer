# Proposal

## Why

`lib/manifest.sh` and `profile.d/load-manifest.sh` currently choose BSD (`stat -f '%m:%z'`) vs. GNU (`stat -c '%Y:%s'`) flags based solely on `uname -s`. On macOS (`Darwin`) or BSD hosts where a managed `profile.d` script prepends GNU `coreutils` (e.g., `/opt/homebrew/gnubin`) to `PATH`, running `shimmer cksum` or `shimmer apply` in an active shell invokes GNU `stat -f '%m:%z'` — where `-f` means `--file-system` — writing multi-line filesystem metadata with omitted checksums into `manifest.tsv` and causing immediate false-positive integrity mismatches (and large-binary verification failures in inherited-`PATH` subshells) on the very next terminal startup.

## What Changes

- Replace `uname -s` OS-name `stat` flag assumptions in `lib/manifest.sh` and `profile.d/load-manifest.sh` with lazy, first-file `stat` format auto-detection and strict single-line `<digits>:<digits>` validation (`-c '%Y:%s'` vs. `-f '%m:%z'`), caching the working flag pair in-process and self-healing if a pre-set `SHIMMER_STAT_FLAG` mismatches the active `stat` binary on `PATH`.
- Guard composite signature assembly (`mtime:size:[checksum]`) so unparseable or failing `stat` output degrades cleanly to empty numeric metadata rather than injecting multi-line output into `manifest.tsv`.
- Add unit and integration Bats regression tests simulating a GNU `stat` shim ahead of BSD `stat` under `uname -s == Darwin` across `shimmer cksum`, fresh-`PATH` `load-manifest.sh` startup, inherited-`gnubin` subshell startup, and `> --max-cksum` binary entries.

## Capabilities

### New Capabilities

<!-- None -->

### Modified Capabilities

- `runtime-integrity`: Require `stat` metadata extraction during manifest compilation and session startup verification to detect and validate the active `stat` binary's format flags (`-c '%Y:%s'` vs. `-f '%m:%z'`) rather than assuming kernel/userland parity via `uname -s`, and reject non-numeric/multi-line `stat` output.

## Impact

- `lib/manifest.sh` (`_manifest__stat_meta`, `manifest__compute_sig`) and bundled `bin/shimmer` (via `mise run build`).
- `profile.d/load-manifest.sh` (`_shimmer_stat_meta`, verification loop, and `_shimmer_*` teardown list).
- `test/unit/lib/manifest.bats` and `test/integration/04_manifest_loader.bats`.
