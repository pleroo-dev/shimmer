# Proposal: Size-Thresholded Signatures and Large File Bypass

## Why

Full-content checksumming on shell session startup incurs significant I/O
latency when large binary executables reside in `bin/`. Adopting a unified
composite signature format (`mtime:size:[checksum]`) with a configurable
`--max-hash` threshold enables instant $O(1)$ metadata verification on large
binaries while maintaining full content integrity checks on shell scripts and
lightweight tools.

## What Changes

- Add `--max-hash=<bytes>` option and `SHIMMER_MAX_HASH` environment variable
  (default: `1048576` bytes / 1MB).
- Update manifest compilation to record a unified composite signature for all
  managed files: `mtime:size:checksum` for files at or below `--max-hash`, and
  `mtime:size:` (omitting checksum) for files exceeding `--max-hash`.
- Update session startup verification in `config.rc` to verify `mtime` and
  `size` first, computing and verifying `cksum` only when a recorded checksum is
  present.
- Update CLI help and documentation to document `--max-hash` and
  `SHIMMER_MAX_HASH`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `runtime-integrity`: Updates `Session Manifest Compilation` and `Session
  Startup Integrity Enforcement` to use size-thresholded composite signatures
  and configurable maximum hash size.
- `symlink-distribution`: Extends command-line options and environment
  variables to include `--max-hash` and `SHIMMER_MAX_HASH`.

## Impact

- Modifies `compile_manifest` and option parsing in `shimmer/bin/shimmer`.
- Updates embedded `config.rc` verification logic.
- Adds test cases for `--max-hash` thresholding in Bats test suite.
- Updates `README.md`.
