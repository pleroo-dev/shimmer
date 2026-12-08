# Shimmer Core Architecture & Invariants

POSIX `sh` shim/symlink manager and startup-manifest loader linking package subtrees (`bin`, `profile.d`) into a target prefix (default `${HOME}/.local`).

## Source Map

- `lib/main.sh` (`main`): CLI entrypoint. Read-only `list` and `dir list` return without locking; all mutations (`apply`, `remove`, `cksum`, `dir add`, `dir remove`, `refactor`) acquire `lock__acquire` with `trap 'lock__release' EXIT INT TERM HUP`. `dir add|remove` and `refactor` automatically transition to `apply` + `manifest__compile`.
- `lib/opts.sh` (`opts__parse`, `opts__normalize`, `opts__show_help`): POSIX option parser populating `CMD__*` globals; options must precede positional category arguments.
- `lib/source.sh` (`source__read`, `source__add`, `source__remove`, `source__list`, `source__default_prefix`): resolves `[sources]` in `${XDG_CONFIG_HOME:-~/.config}/shimmer/sources.list` (fallback `${XDG_STATE_HOME:-~/.local/state}/shimmer/sources.list`); defaults omitted prefix to `<parent>-<source_basename>` from canonical `realpath` (`<source_basename>` when parent is `/`).
- `lib/link.sh` (`link__apply`, `link__remove`, `link__list`, `link__make_relative`): computes pure POSIX relative symlinks, dynamic sequence padding `max(2, digits(max_seq))` for `profile.d` (`{padded_seq}--{prefix}--{pkg}--{basename}`, root omit `{pkg}`, `load-manifest.sh` fixed to `shimmer--load-manifest.sh`), `bin/` collision and external-file coexistence fallback (`{pkg}--{basename}`), and pre-mutation superseded link pruning.
- `lib/manifest.sh` (`manifest__compile`, `manifest__compute_sig`): writes `manifest.tsv` + `manifest.cksum` (`mtime:size:[cksum]`, omitting `cksum` above `--max-cksum`), sorting `profile.d` links with `sort -Vf` and skipping duplicate canonical script targets with `log__warn`.
- `lib/refactor.sh` (`refactor__parse_items`, `refactor__create_overlay`): builds non-invasive shadow overlays under `${XDG_CONFIG_HOME}/shimmer/refactor/<as>/` supporting directory expansion and `FILE:alias` renames.
- `lib/lock.sh` (`lock__acquire`, `lock__release`, `lock__path`): atomic `mkdir` lock `${state_dir}/shimmer-<cksum>.lock.d` with `pid` stale-lock reclamation.
- `lib/log.sh` (`log__err`, `log__warn`): `stderr` diagnostics (`log__err` returns `1`; `log__warn` returns `0`).
- `profile.d/load-manifest.sh` & `lib/debug/path-delta.sh`: standalone sourced or eval-streamed session loader implementing `SHIMMER_INTEGRITY_MODE` (`halt|skip|warn|auto-update`, with `auto-update` gated to interactive TTY or `SHIMMER_CI=1`), `SHIMMER_DEBUG_MODE` (`timed|paused`), pre/post hooks, and `_shimmer_seen_targets` duplicate-source guard.
- `bin/shimmer`: **generated** standalone executable concatenated by `scripts/build.sh` from `lib/{log,lock,source,refactor,opts,link,manifest,main}.sh` + `main "$@"`. Never edit `bin/shimmer` directly; `.serena/project.yml` ignores `bin/shimmer` so LSP symbol lookups resolve canonical `lib/*.sh` definitions.
- `openspec/specs/` & `openspec/changes/`: living OpenSpec behavioral specifications and change proposals.

## Related Memories

- Read `mem:tech_stack` for target POSIX shell matrix (`bash`, `dash`, `ksh`, `mksh`, `yash`), pinned `mise` toolchain versions, and Bash LSP behavior on `.sh` vs `.bats` files.
- Read `mem:conventions` before writing or refactoring shell code for strict POSIX constraints (no `local`/arrays), mandatory `${var}` braces (`.shellcheckrc`), `<module>__<fn>` / `_shimmer_*` scoping rules, and `getoptions`/`shdoc` patterns.
- Read `mem:suggested_commands` for `mise` build, unit/integration test, ShellCheck/shfmt/markdownlint, OpenSpec, and Docker multi-shell matrix commands.
- Read `mem:task_completion` before finishing any change for mandatory `bin/shimmer` bundle rebuilds and full CI verification gates.
