# Tech Stack & Toolchain

- **Language & Target Runtimes**: Strict POSIX `sh` (`#!/usr/bin/env sh`, `set -eu`), tested across `bash` (3.2, 5.x), `dash` (0.5.12 comparison baseline), `busybox`, `ksh`, `mksh`, and `yash` via `docker.io/alganet/shell-versions:all` (`dockerfile.ci`).
- **Environment & Task Runner**: `mise` (`.mise.toml`).
- **Pinned Tooling**:
  - `bats` (`1.14.0`): unit tests in `test/unit/lib/*.bats`, integration tests in `test/integration/*.bats`, shared helpers in `test/test_helper.bash`.
  - `shellcheck` (`0.x`): run with `-s sh` and `.shellcheckrc` (`enable=require-variable-braces`).
  - `shfmt` (`3.x`): run with `-ln posix -i 2 -ci`.
  - `markdownlint-cli2` (`0.x`): configured via `.markdownlint-cli2.yaml`.
  - `ko1nksm/getoptions` & `gengetoptions` (`3.x`): POSIX option parser generator backing `lib/opts.sh`.
  - `gum` (`2.x`): CLI UX utility dependency in `.mise.toml`.
- **Specifications**: OpenSpec (`openspec/config.yaml`, `schema: spec-driven`).
- **Serena / LSP Notes**:
  - `bash-language-server` indexes the 15 canonical shell files (`lib/*.sh`, `lib/debug/path-delta.sh`, `profile.d/load-manifest.sh`, `scripts/*`; `bin/shimmer` is ignored in `.serena/project.yml` to prevent duplicate bundle matches).
  - Dynamic sourcing in `profile.d/load-manifest.sh` emits expected LSP non-constant source warnings.
  - `.bats` files are not indexed by `bash-language-server`; inspect/edit `test/**/*.bats` via `s.fs` and `s.edit.replace_content`.
