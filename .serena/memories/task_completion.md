# Task Completion Checklist

1. **Rebuild Bundle**: After any edit to `lib/*.sh`, run `mise run build` so standalone `bin/shimmer` stays in sync (see `mem:core` for bundle architecture).
2. **Format Shell Sources**: Run `mise run fmt` (`shfmt -ln posix -i 2 -ci -w`).
3. **Run Full Local CI**: Execute `mise run ci` (see `mem:suggested_commands`) and verify zero warnings/failures across:
   - `shellcheck -s sh` (respecting `require-variable-braces`; see `mem:conventions`),
   - `shfmt` POSIX formatting check,
   - `markdownlint-cli2` on docs and `openspec/**/*.md`,
   - Bats unit (`test/unit/lib/*.bats`) and integration (`test/integration/*.bats`) suites,
   - `openspec validate --specs --strict`.
4. **Multi-Shell Portability Check**: For changes touching shell parsing, parameter expansions, traps, `stat`/`sort` flags, or `profile.d/load-manifest.sh`, run `mise run ci::docker` when Docker is available.
