# Spec Delta

## ADDED Requirements

### Requirement: Portable Stat Binary Metadata Extraction

Both manifest compilation (`shimmer apply`, `shimmer cksum`) and session startup verification (`load-manifest.sh`) SHALL extract file `<mtime>:<size>` metadata by validating single-line numeric output against the active `stat` binary on `PATH` (`-c '%Y:%s'` vs. `-f '%m:%z'`), caching the verified format flags in-process and never emitting multi-line or non-numeric metadata into signatures.

#### Scenario: Manifest compilation on Darwin or BSD with GNU stat on PATH
- **WHEN** `uname -s` reports `Darwin` or `*BSD*` while `stat` on `PATH` resolves to GNU `stat` (such as `/opt/homebrew/gnubin/stat`) during `shimmer apply` or `shimmer cksum`
- **THEN** `shimmer` detects and caches `-c '%Y:%s'`, records valid single-line `<mtime>:<size>:[checksum]` signatures in `manifest.tsv`, and a subsequent fresh shell startup using BSD `/usr/bin/stat` verifies every entry with zero false-positive mismatches

#### Scenario: Startup verification with inherited GNU stat and large binaries
- **WHEN** `load-manifest.sh` is sourced in a subshell on `Darwin` or `*BSD*` that inherits GNU `stat` on `PATH` and `manifest.tsv` contains entries exceeding `--max-cksum` (whose checksums are omitted)
- **THEN** `load-manifest.sh` detects and caches `-c '%Y:%s'` and verifies both small checksummed entries and metadata-only large binary entries without false mismatches or fallback re-checksumming

#### Scenario: Self-healing on stale SHIMMER_STAT_FLAG override
- **WHEN** `SHIMMER_STAT_FLAG` and `SHIMMER_STAT_FMT` are pre-set to flags incompatible with the active `stat` binary on `PATH`
- **THEN** metadata extraction detects the non-numeric output, probes `-c '%Y:%s'` and `-f '%m:%z'` to cache the working flag pair, and returns valid `<mtime>:<size>` integers

#### Scenario: Graceful single-line degradation when stat fails
- **WHEN** `stat` cannot produce valid `<digits>:<digits>` output under either format
- **THEN** metadata extraction records empty `mtime` and `size` components (`::`) without writing multi-line output or corrupting `manifest.tsv` row structure
