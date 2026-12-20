# Proposal

## Why

Bug reporters currently have to assemble ad-hoc `mktemp` environments to reproduce filesystem, symlink, or POSIX-shell edge cases, and newcomers following the tutorial in `docs/index.html` (`#tutorial`) must run manual temporary-directory snippets. Defining a single semantic directory-based scenario spec paired with `dockerfile.sandbox` serves both deterministic bug reproduction (via read-only host mounts) and interactive, self-verifying feature walkthroughs.

## What Changes

- **Semantic directory-based scenario spec**: Define optional scenario entries (`README.md`, `env`, `sources/`, `external/`, `target/`, `config/`, `state/`, `setup.sh`, `run.sh`, `verify.sh`) staged as an ephemeral writable copy into `HOME=/sandbox` from read-only host mounts (`/scenario:ro`) or built-in scenarios.
- **Multi-shell `dockerfile.sandbox` and runtime**: Build on `docker.io/alganet/shell-versions:all` with flexible build-arg default shell/version selection plus runtime `--shell`/`--version` override against `/opt/shvr/manifest.txt`, staging `/opt/shimmer` (`bin/shimmer`, `profile.d/load-manifest.sh`) and a POSIX entrypoint supporting interactive, scripted, `--verify`, and `--list` modes.
- **Built-in walkthrough scenarios**: Ship four starter scenarios under `sandbox/scenarios/` aligned with `docs/index.html` (`01-quickstart`, `02-collisions`, `03-refactor-overlay`, `04-manifest-and-debug`), each backed by `verify.sh`.
- **Modular `mise` task include**: Add `sandbox/tasks.toml` included from `.mise.toml` via `[task_config] includes = ["sandbox/tasks.toml"]`, exposing `sandbox`, `sandbox:build`, `sandbox:list`, `sandbox:verify`, and per-scenario tasks (`sandbox:01-quickstart`, etc.) without splitting existing CI or release tasks.
- **Documentation updates**: Update `README.md` and `docs/index.html` (`#tutorial`) with `docker build`/`docker run` examples targeting the latest `bash`, `dash`, `ksh`, and `zsh` versions and guidance for submitting minimal bug-repro directories.
- **Follow-up TODO (advanced alternative scenario)**: Track a testable advanced scenario demonstrating a more complex setup (custom dotfiles / `home/` overlay, multi-source sequence widening, and `setup.sh` filesystem edge cases) as a documented follow-up item.

## Capabilities

### New Capabilities

- `sandbox-scenarios`: Semantic directory-based scenario layout, read-only mount isolation with ephemeral staging, multi-shell build/runtime selection on `alganet/shell-versions:all`, sandbox execution modes, built-in walkthrough scenarios, and `sandbox/tasks.toml` task integration.

### Modified Capabilities

None.

## Impact

- **New files**: `sandbox/resolve-shell.sh`, `sandbox/entrypoint.sh`, `sandbox/tasks.toml`, `sandbox/scenarios/{01-quickstart,02-collisions,03-refactor-overlay,04-manifest-and-debug}/*`, and Bats tests for the shell resolver and entrypoint.
- **Modified files**: `dockerfile.sandbox` (replacing empty placeholder), `.mise.toml` (`[task_config] includes`), `README.md`, and `docs/index.html`.
- **Compatibility**: Purely additive developer/documentation capability; no changes to the `shimmer` CLI contract, manifest v1 format, or release versioning.
