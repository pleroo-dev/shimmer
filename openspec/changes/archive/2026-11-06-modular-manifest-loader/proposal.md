# Proposal: Modular Manifest Loader and XDG State Relocation

## Why

Currently, `shimmer/bin/shimmer` generates a monolithic `config.rc` script that
intermixes static shell loader code with dynamic manifest data, requiring ~180
lines of nested here-doc templates and complex self-modifying code. Decoupling
the static loader into a versioned, self-hosted script in
`shimmer/profile.d/load-manifest.sh` and storing pure data in XDG-compliant
`${SHIMMER_MANIFEST_DIR:-${XDG_STATE_HOME:-~/.local/state}/shimmer}/manifest.tsv`
makes the architecture modular, robust, and DRY.

## What Changes

- Add a standalone, self-hosted loader script at
  `shimmer/profile.d/load-manifest.sh` which links to
  `${TARGET_DIR}/profile.d/shimmer--load-manifest.sh`.
- Relocate dynamic manifest data from `${TARGET_DIR}/shimmer/config.rc` to
  `${SHIMMER_MANIFEST_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}/shimmer}/manifest.tsv`
  (with sidecar `manifest.hash`).
- Simplify `compile_manifest` in `shimmer/bin/shimmer` to generate pure TSV data
  and its checksum, eliminating nested shell script templating.
- Exclude `load-manifest.sh` from `manifest.tsv` during package scanning so the
  loader does not redundantly loop-source itself.
- Simplify `auto-update` mode in `load-manifest.sh` to overwrite `manifest.tsv`
  and update `manifest.hash` directly without self-modifying code.
- Update documentation and test suites to source `load-manifest.sh` and inspect
  the new state path.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `runtime-integrity`: Updates manifest storage to XDG-compliant state path
  and specifies modular execution via `shimmer/profile.d/load-manifest.sh`.
- `symlink-distribution`: Specifies self-hosting linking of
  `shimmer/profile.d/load-manifest.sh` into `${TARGET_DIR}/profile.d/`.

## Impact

- Adds `shimmer/profile.d/load-manifest.sh`.
- Simplifies `compile_manifest` in `shimmer/bin/shimmer`.
- Updates Bats test fixtures and assertions.
- Updates documentation in `README.md`.
