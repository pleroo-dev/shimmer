# Tasks

## 1. Shell Resolver & Sandbox Image

- [x] 1.1 Implement POSIX `sandbox/resolve-shell.sh` resolving `<family>` and `<version|latest>` against `/opt/shvr/manifest.txt` (exiting non-zero with matching entries on unknown inputs) and add unit tests in `test/unit/scripts/resolve-shell.bats`, verifying `shellcheck -s sh sandbox/resolve-shell.sh` and `bats test/unit/scripts/resolve-shell.bats` pass.
- [x] 1.2 Implement `dockerfile.sandbox` on `docker.io/alganet/shell-versions:all` with `SHELL_FAMILY` and `SHELL_VERSION` build-arg resolution, `/opt/shimmer` staging, and `/opt/shimmer-sandbox` assets, verifying builds succeed for latest `bash`, `dash`, `ksh`, and `zsh`.

## 2. Sandbox Entrypoint & Ephemeral Staging

- [x] 2.1 Implement POSIX `sandbox/entrypoint.sh` supporting scenario resolution (positional name -> `/scenario` -> blank sandbox), read-only copy staging into `HOME=/sandbox` (`sources/`, `external/`, `target/`, `config/`, `state/`), `env` and `setup.sh` execution, runtime `--shell`/`--version` override, `--interactive`, `--verify`, and `--list`, verifying `shellcheck -s sh sandbox/entrypoint.sh` and `shfmt -ln posix -i 2 -ci -d sandbox/*.sh` pass.
- [x] 2.2 Add Bats tests in `test/integration/sandbox_entrypoint.bats` covering semantic staging, `:ro` host non-mutation, `setup.sh`/`run.sh`/`verify.sh` flow, and mode flags, verifying `bats test/integration/sandbox_entrypoint.bats` passes.

## 3. Built-In Starter Scenarios

- [x] 3.1 Author `sandbox/scenarios/01-quickstart/` and `sandbox/scenarios/02-collisions/` (`README.md`, semantic folders, `run.sh`, `verify.sh`), verifying both pass `--verify` in the sandbox container.
- [x] 3.2 Author `sandbox/scenarios/03-refactor-overlay/` and `sandbox/scenarios/04-manifest-and-debug/` (`README.md`, semantic folders, `run.sh`, `verify.sh`), verifying both pass `--verify` in the sandbox container across `bash`, `dash`, `ksh`, and `zsh`.

## 4. Mise Task Include & Documentation

- [x] 4.1 Create `sandbox/tasks.toml` (`sandbox`, `sandbox:build`, `sandbox:list`, `sandbox:verify`, `sandbox:01-quickstart`, `sandbox:02-collisions`, `sandbox:03-refactor-overlay`, `sandbox:04-manifest-and-debug`) and include it from `.mise.toml` via `[task_config] includes = ["sandbox/tasks.toml"]`, verifying `mise tasks` lists all sandbox tasks and `mise run ci::docker:build` still succeeds cleanly.
- [x] 4.2 Update `README.md` and `docs/index.html` (`#tutorial`) with sandbox usage, `docker build`/`docker run` examples targeting latest `bash`, `dash`, `ksh`, and `zsh`, and minimal bug-repro directory guidance, verifying `mise run lint:md` passes.

## 5. End-to-End Verification

- [x] 5.1 Run `mise run fmt`, `mise run ci`, `mise run sandbox:verify`, and `openspec validate sandbox --strict` to confirm formatting, linting (including `sandbox/*.sh`), Bats tests, built-in scenario verifications, and strict OpenSpec validation pass cleanly.

## Workflow follow-up

- **TODO (advanced alternative scenario)**: Add a testable advanced scenario (e.g., `sandbox/scenarios/05-advanced-complex/`) demonstrating a more complex setup — optional `home/` custom-dotfile overlay, multi-source sequence widening, and `setup.sh` edge cases (dangling symlinks, legacy read-only `manifest.cksum`) verified across `bash`, `dash`, `ksh`, and `zsh`.
- Archive `sandbox` via `/openspec-archive-change sandbox` once implementation and review are complete.
