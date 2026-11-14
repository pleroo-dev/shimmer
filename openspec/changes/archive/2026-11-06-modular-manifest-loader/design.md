# Design: Modular Manifest Loader and XDG State Relocation

## Context

See `proposal.md` for background and motivation. `shimmer/bin/shimmer`
previously generated a monolithic `config.rc` combining static shell loader
functions with dynamic manifest entries. This design modularizes the system into
a static, self-hosted shell loader script (`shimmer/profile.d/load-manifest.sh`)
and pure dynamic data stored in XDG-compliant state directories.

## Goals / Non-Goals

**Goals:**

- Separate static shell loading logic from dynamic manifest data.
- Provide a clean, standalone, self-hosted loader script at
  `shimmer/profile.d/load-manifest.sh`.
- Store dynamic manifest records in
  `${SHIMMER_MANIFEST_DIR:-${XDG_STATE_HOME:-~/.local/state}/shimmer}/manifest.tsv`
  alongside `manifest.hash`.
- Reduce `shimmer/bin/shimmer` code complexity by stripping ~180 lines of
  nested shell code templates.
- Prevent loader recursion by excluding `load-manifest.sh` from `manifest.tsv`.
- Enable atomic, direct overwrites of `manifest.tsv` during `auto-update`
  without modifying executable shell code.

**Non-Goals:**

- Changing option precedence or category namespacing rules.
- Introducing external template engines or non-POSIX dependencies.

## Decisions

### Decision 1: Self-Hosted Static Loader Script

The loader logic is authored as a dedicated, versioned POSIX script at
`shimmer/profile.d/load-manifest.sh`.

When `shimmer` links packages into `${TARGET_DIR}`, standard self-hosting links
it as `${TARGET_DIR}/profile.d/shimmer--load-manifest.sh`.

Users source it in `.bashrc` or `.zshrc`:

```sh
. "${HOME}/.local/profile.d/shimmer--load-manifest.sh"
```

### Decision 2: XDG-Compliant Runtime State Directory

Manifest data is separated from target bin/profile trees and stored in
accordance with the XDG Base Directory specification:

```text
${SHIMMER_MANIFEST_DIR:-${XDG_STATE_HOME:-~/.local/state}/shimmer}/
├── manifest.tsv    # Raw data records: TYPE <TAB> TARGET <TAB> SIG <TAB> REL
└── manifest.hash   # Checksum of manifest.tsv for step-zero tamper detection
```

### Decision 3: Loader Self-Exclusion

During package scanning, `compile_manifest` in `shimmer/bin/shimmer` ignores any
script named `*load-manifest.sh` or `shimmer--load-manifest.sh`, ensuring the
orchestrator script is not recursively looped over by itself.

### Decision 4: Direct Data Rewrites in Auto-Update

When `auto-update` runs in an authorized session (interactive TTY or
`SHIMMER_CI=1`), updated composite signatures are written directly to
`manifest.tsv`, followed by recalculating `manifest.hash`. No code files or
awk scripts are required.

## Risks / Trade-offs

- **Transitioning from config.rc:** Users with existing `.bashrc` entries
  pointing to `${TARGET_DIR}/shimmer/config.rc`.
  → *Mitigation:* Document the updated sourcing path in `README.md` and CLI
  help output.
