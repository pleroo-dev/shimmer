# Suggested Commands

- `mise install` — install pinned toolchain defined in `.mise.toml`.
- `mise run build` — concatenate `lib/*.sh` via `scripts/build.sh` and format `bin/shimmer` with `shfmt`.
- `mise run test` — rebuild `bin/shimmer` and run all Bats unit and integration tests (`bats -r test`).
- `mise run test <shell>` — run Bats suite targeting a specific shell (`bash`, `dash`, `ksh`, `yash`) via `SHIMMER_TEST_SHELL`.
- `bats test/unit/lib/<module>.bats` — run a single unit test suite directly during iteration.
- `mise run lint` — run `shellcheck -s sh bin/shimmer profile.d/load-manifest.sh lib/*.sh scripts/*.sh`.
- `mise run lint:fmt` — check formatting with `shfmt -ln posix -i 2 -ci -d`.
- `mise run fmt` — format shell scripts in place with `shfmt -ln posix -i 2 -ci -w`.
- `mise run lint:md` — lint Markdown docs and `openspec/**/*.md` with `markdownlint-cli2`.
- `openspec validate --specs --strict` — strictly validate canonical OpenSpec specs.
- `mise run ci` — run full local verification (`lint`, `lint:fmt`, `lint:md`, `test`, `openspec validate --specs --strict`).
- `mise run ci::docker` — build `dockerfile.ci` and run 4-shard multi-shell Docker verification matrix (`bash`, `dash`, `ksh`, `yash`).
- `mise run ci:all` — run `ci` followed by `ci::docker`.
