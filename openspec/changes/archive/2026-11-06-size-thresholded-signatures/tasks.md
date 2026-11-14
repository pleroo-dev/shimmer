# Tasks: Size-Thresholded Signatures and Large File Bypass

## 1. Option Parsing & Configuration

- [x] 1.1 Add `--max-hash=<bytes>` option and `SHIMMER_MAX_HASH` environment
  variable support in `shimmer/bin/shimmer` (default: `1048576`).
- [x] 1.2 Update `show_help` in `shimmer/bin/shimmer` to document `--max-hash`
  and `SHIMMER_MAX_HASH`.
- [x] 1.3 Add test in `test/08_options.bats` verifying `--max-hash` option
  precedence.

## 2. Size-Thresholded Manifest Compilation

- [x] 2.1 Update `compile_manifest` in `shimmer/bin/shimmer` to record composite
  signatures (`mtime:size:[checksum]`), omitting checksums for files exceeding
  `--max-hash`.
- [x] 2.2 Update `test/11_manifest.bats` verifying that small files record
  checksums and large files record `mtime:size:` with checksum omitted.

## 3. Fast Metadata-First Verification (config.rc)

- [x] 3.1 Update verification in `config.rc` to parse composite signatures,
  evaluating `mtime` and `size` first and conditionally computing `cksum`.
- [x] 3.2 Update `auto-update` mode in `config.rc` to regenerate composite
  signatures when updating modified entries.
- [x] 3.3 Update `test/12_integrity_modes.bats` verifying that metadata changes
  trigger integrity warnings and that large files verify without content reads.

## 4. Documentation & Verification

- [x] 4.1 Update `README.md` documenting `--max-hash`, `SHIMMER_MAX_HASH`, and
  the size-thresholded signature behavior.
- [x] 4.2 Run `mise run ci` to verify that all modular tests, linters, and
  strict OpenSpec validation pass.
