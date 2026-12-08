# Shell & Project Conventions

- **Strict POSIX `sh` Subset**:
  - Forbidden: `local`, arrays, `[[ ... ]]`, `$'...'`, process substitution, `source` (use `.`), non-POSIX `ln -r` (use `link__make_relative`).
  - Platform portability: probe active binary capabilities rather than `uname -s` (e.g., `_manifest__stat_meta` / `_shimmer_stat_meta` validating single-line `<digits>:<digits>` output across GNU `-c '%Y:%s'` vs. BSD `-f '%m:%z'`, and `sort -Vf` with `sort -f` fallback).
- **Mandatory Variable Braces**: `.shellcheckrc` enforces `enable=require-variable-braces`. Always write `${var}` instead of `$var` (except positional/special parameters `$1`, `$@`, `$*`, `$#`, `$?`, `$$`, `$!`).
- **Namespacing & Variable Hygiene (No `local`)**:
  - Public functions: `<module>__<fn>` (`link__apply`, `manifest__compile`, `source__add`).
  - Private module helpers: `_<module>__<fn>` (`_link__get_sources`, `_manifest__resolve_hop`).
  - Module/CLI state globals: `UPPER__NAME` (`CMD__MODE`, `LOCK__FILE`, `SOURCE__ACTIVE_SOURCES`).
  - Function-internal scratch variables: leading underscore `_var`, explicitly initialized before use.
  - Sourced startup loader (`profile.d/load-manifest.sh`): runs inside the user's interactive shell; prefix all internal variables and helper functions with `_shimmer_` and `unset` them before returning.
- **Bundling & Module Headers**:
  - `lib/*.sh` starts with `# shellcheck shell=sh ...` (stripped by `scripts/build.sh` via `grep -Ev '^# shellcheck'`) and `shdoc` annotations (`# @name`, `# @brief`, `# @description`, `# @arg`, `# @return`).
  - Fixed concatenation order in `scripts/build.sh`: `log lock source refactor opts link manifest main`.
- **Generated Option Parser**: `opts__parse` in `lib/opts.sh` follows `gengetoptions` structure adapted with `${...}` braces; if regenerating with `gengetoptions`, restore braced expansions so `shellcheck` passes.
