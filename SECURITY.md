# Security Policy

## Supported Versions

Security fixes are released on the latest version of the active Contract epoch
(`v<CONTRACT>.<YYYYMM>.<N>`). Earlier releases are not backported.

## Reporting a Vulnerability

Please do **not** open a public GitHub issue for suspected security
vulnerabilities. Instead, report them via
[GitHub Private Vulnerability Reporting](https://github.com/pleroo-dev/shimmer/security/advisories/new).

Include where possible:

- The affected version (`shimmer --version`).
- Your OS, shell, and relevant environment variables (such as
  `SHIMMER_INTEGRITY_MODE` or `SHIMMER_MANIFEST_DIR`).
- Steps to reproduce or a minimal proof of concept.

## Security Model

`shimmer` verifies shell startup scripts against a versioned, checksum-protected
manifest (`manifest.tsv` v1), controlled by `SHIMMER_INTEGRITY_MODE` (`halt`,
`skip`, `warn`, or `auto-update`). Automatic manifest updates during startup
require an interactive TTY or explicit `SHIMMER_CI=1` opt-in to reduce silent
tampering risk.
