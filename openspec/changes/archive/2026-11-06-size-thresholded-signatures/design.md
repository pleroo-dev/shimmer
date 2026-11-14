# Design: Size-Thresholded Signatures and Large File Bypass

## Context

See `proposal.md` for background and motivation. Sourcing `config.rc` during
shell initialization previously performed full content checksums (`cksum`) on
all managed files, including large binaries in `bin/`. This caused measurable
disk I/O and startup delays. This design introduces a unified composite
signature format (`mtime:size:[checksum]`) with a configurable `--max-hash`
threshold.

## Goals / Non-Goals

**Goals:**

- Eliminate binary disk I/O bottlenecks during shell session startup.
- Establish a single, consistent signature format for all manifest entries:
  `mtime:size:[checksum]`.
- Provide `--max-hash=<bytes>` option and `SHIMMER_MAX_HASH` environment
  variable with a performant default (`1048576` bytes / 1MB).
- Perform full content checksumming on files at or below the threshold.
- Perform instant $O(1)$ metadata verification (`mtime:size`) on files above
  the threshold.

**Non-Goals:**

- Replacing POSIX `cksum` with external cryptographic packages.
- Caching binary executables in memory.

## Decisions

### Decision 1: Unified Composite Signature Format

Each manifest line in `config.rc` stores a composite signature:

```text
TYPE <TAB> TARGET <TAB> MTIME:SIZE:[CHECKSUM] <TAB> REL_PATH
```

- If `size <= max_hash`: stores `mtime:size:checksum` (e.g.
  `1730982341:1420:2847192841`).
- If `size > max_hash`: stores `mtime:size:` with the checksum omitted (e.g.
  `1730982341:157286400:`).

### Decision 2: Max-Hash Threshold Option and Environment Precedence

Threshold precedence:

1. `--max-hash=<bytes>` command-line option.
2. `SHIMMER_MAX_HASH` environment variable.
3. Default: `1048576` (1MB).

Setting `--max-hash=0` forces metadata-only tracking across all files.

### Decision 3: Fast Metadata-First Verification in config.rc

When `config.rc` executes:

1. Extracts current `mtime` and `size` in a single `stat` call.
2. Verifies whether current `mtime` and `size` match expected values. If either
   differs, an immediate mismatch is flagged.
3. If expected checksum is present, computes and compares `cksum`. If expected
   checksum was omitted, verification succeeds immediately without reading file
   contents.

### Decision 4: Portable Inode Metadata Extraction

To extract `mtime` and `size` without external dependencies across Linux and
macOS:

```sh
_meta="$(stat -c '%Y:%s' "$file" 2>/dev/null || stat -f '%m:%z' "$file" 2>/dev/null)"
_curr_mtime="${_meta%%:*}"
_curr_size="${_meta#*:}"
```

## Risks / Trade-offs

- **Timestamp resetting:** An attacker with local write permissions could modify
  a large binary and use `touch -r` to restore its mtime.
  → *Mitigation:* Binaries in `bin/` are monitored for state change without
  execution during startup. Shell profile scripts in `profile.d` are well below
  the 1MB threshold and always receive full content checksumming.
