# Design

## Context

See [proposal.md](proposal.md) for motivation. Current repository anchors:

- `dockerfile.sandbox` is an empty placeholder alongside `dockerfile.ci` (which already uses `docker.io/alganet/shell-versions:all`).
- `scripts/curate-shell-manifest.sh` shows how `/opt/shvr/manifest.txt` indexes installed shells as `/opt/<family>_<version>/bin/<family>`.
- `docs/index.html` (`#tutorial` and How-To cards) uses a manual `mktemp -d` walkthrough.
- `test/test_helper.bash` already demonstrates clean XDG isolation (`HOME`, `XDG_CONFIG_HOME`, `XDG_STATE_HOME`, `XDG_DATA_HOME`).
- `.mise.toml` defines ~18 default workflow tasks; `mise` supports `[task_config] includes` for modular task files without introducing `-E` environments.

## Goals / Non-Goals

**Goals:**

- Serve bug reproduction (host-mounted `:ro` directory) and interactive/scripted tutorial walkthroughs with one minimal, semantic directory contract.
- Reuse `docker.io/alganet/shell-versions:all` base layers without requiring `mise` or `bats` inside the sandbox image.
- Support build-time default shell/version selection and runtime `--shell`/`--version` overrides, with documented examples targeting latest `bash`, `dash`, `ksh`, and `zsh`.
- Expose `sandbox`, `sandbox:build`, `sandbox:list`, `sandbox:verify`, and per-scenario tasks via `sandbox/tasks.toml` included from `.mise.toml`.

**Non-Goals:**

- Replacing the Bats unit/integration suite or `mise run ci::docker` multi-shell matrix.
- Splitting existing CI, lint, test, or release tasks into `MISE_ENV` profiles.
- Implementing the advanced `home/` dotfile overlay scenario in this initial change (tracked as a follow-up TODO).

## Decisions

### D1: `dockerfile.sandbox` on `alganet/shell-versions:all` with `sandbox/resolve-shell.sh`

Stage Shimmer at `/opt/shimmer/{bin/shimmer,profile.d/load-manifest.sh}` and sandbox assets at `/opt/shimmer-sandbox/{resolve-shell.sh,entrypoint.sh,scenarios/}`.

Use build args `SHELL_FAMILY` (default `bash`) and `SHELL_VERSION` (default `latest`) resolved at build time by `sandbox/resolve-shell.sh` against `/opt/shvr/manifest.txt`:

- `latest`: filters `/opt/${family}_` and picks the highest version via `sort -V | tail -n 1`.
- Version prefix (e.g., `3.2`, `0.5.12`, `1.0`, `5.9`): filters `/opt/${family}_${version}` and picks the highest match via `sort -V | tail -n 1`.
- Unmatched family or version: prints available matches to `stderr` and exits non-zero.

Symlink `/usr/local/bin/sandbox-shell` to the resolved absolute binary path and store the resolved path in `/opt/shimmer-sandbox/default-shell` so the entrypoint always exports a real full binary path as `SHELL` (avoiding conflating a short family name with Docker's `SHELL` instruction or `ENV SHELL`). At runtime, `--shell <family>` and `--version <ver>` invoke the same `resolve-shell.sh` script against `/opt/shvr/manifest.txt`.

*Alternative considered:* Lightweight `alpine` image for tutorials plus a separate `matrix` stage. Rejected because sharing `alganet/shell-versions:all` with `dockerfile.ci` reuses cached layers and enables historical shell-version bug repros immediately without maintaining two Dockerfiles/stages.

### D2: Semantic scenario staging into ephemeral `HOME=/sandbox`

```text
  Source (/scenario or built-in)          Container runtime (HOME=/sandbox)
  ==============================          =================================
  sources/   (optional)  --cp -RP-->      /sandbox/sources/
  external/  (optional)  --cp -RP-->      /sandbox/external/
  target/    (optional)  --cp -RP-->      /sandbox/.local/
  config/    (optional)  --cp -RP-->      /sandbox/.config/shimmer/
  state/     (optional)  --cp -RP-->      /sandbox/.local/state/shimmer/
```

The entrypoint creates `/sandbox/.local/{bin,profile.d}`, `/sandbox/.config/shimmer`, `/sandbox/.local/state/shimmer`, and `/sandbox/.local/share`, then copies any present semantic subdirectories with `cp -RP` (preserving symlinks, never mutating `/scenario`). It exports:

- `HOME=/sandbox`
- `XDG_CONFIG_HOME=/sandbox/.config`
- `XDG_STATE_HOME=/sandbox/.local/state`
- `XDG_DATA_HOME=/sandbox/.local/share`
- `PATH="/sandbox/.local/bin:/opt/shimmer/bin:${PATH}"`
- `SHELL="<resolved-shell-path>"`

Execution sequence after staging:

1. Source `env` if present (using POSIX `.`).
2. Run `setup.sh` with the resolved shell (or `/bin/sh`) if present.
3. If `--verify`: run `run.sh` (if present), then `verify.sh`, exiting with `verify.sh`'s status.
4. Else if `run.sh` exists: execute `run.sh`; if `--interactive` is also set, `exec "${SHELL}" -i` afterward in `/sandbox`.
5. Else: print `README.md` (if present) and `exec "${SHELL}" -i` in `/sandbox`.

*Alternative considered:* Mirroring literal dotfiles (`home/.config/shimmer/...`). Rejected as the primary layout because hidden dot-directories are harder to author, browse, and attach to bug reports; an optional `home/` escape hatch is preserved for the advanced follow-up TODO.

### D3: `sandbox/tasks.toml` included from `.mise.toml`

Place sandbox tasks in `sandbox/tasks.toml`:

- `sandbox` (interactive shell or pass-through scenario/mount)
- `sandbox:build` (`docker build -f dockerfile.sandbox ...`)
- `sandbox:list` (`docker run --rm ... --list`)
- `sandbox:verify` (runs `--verify` for all four built-in starter scenarios)
- `sandbox:01-quickstart`, `sandbox:02-collisions`, `sandbox:03-refactor-overlay`, `sandbox:04-manifest-and-debug`

Include it from `.mise.toml` via:

```toml
[task_config]
includes = ["sandbox/tasks.toml"]
```

*Alternative considered:* `.mise.sandbox.toml` with `-E sandbox`. Rejected because requiring `-E sandbox` adds friction to tutorial commands and prevents default `mise run` tasks from referencing `sandbox:verify` directly.

### D4: Built-in starter scenarios

1. `01-quickstart`: Mirrors `docs/index.html` `#tutorial` (single package under `sources/`, `shimmer dir add`, inspect relative symlinks, execute command, remove).
2. `02-collisions`: Two packages providing the same binary name plus an unmanaged entry in `target/bin/`, showcasing fallback names and external preservation.
3. `03-refactor-overlay`: Unmanaged tools under `external/` adapted via `shimmer refactor --as=...` without mutating upstream files.
4. `04-manifest-and-debug`: Self-hosted `/opt/shimmer` + `sources/`, running `load-manifest.sh` with `SHIMMER_DEBUG_MODE=timed` and demonstrating `SHIMMER_INTEGRITY_MODE=halt`.

## Risks / Trade-offs

- **`dockerfile.ci` `COPY .mise.toml .mise.toml` with `[task_config] includes`** → During implementation, verify `mise run ci::docker:build` explicitly. If `mise install --yes bats` errors when `sandbox/tasks.toml` is missing in the CI build context, copy `sandbox/tasks.toml` alongside `.mise.toml` in `dockerfile.ci` or guard the include.
- **Minimal utilities inside `alganet/shell-versions:all`** (no `git` or `tree`) → Write `resolve-shell.sh`, `entrypoint.sh`, and built-in scenario scripts strictly in POSIX `sh` using standard coreutils (`cp`, `ls`, `find`, `sort`, `grep`, `awk`, `sed`, `cat`).
- **Dangling symlinks and special permissions in bug repros** → `cp -RP` preserves symlinks without dereferencing; `setup.sh` handles permissions (`chmod 444`), timestamps (`touch -t`), and generated symlinks that git/tarballs do not preserve cleanly.
- **`ARG SHELL` vs `ENV SHELL`** → Use distinct build arg names (`SHELL_FAMILY`, `SHELL_VERSION`) and resolve to `/opt/<family>_<version>/bin/<family>` before exporting `SHELL` so neither Dockerfile's `SHELL` directive nor interactive shells see a bare family name.

## Migration Plan

Purely additive change. No migration required for existing users, CI matrix runs, or release automation.
