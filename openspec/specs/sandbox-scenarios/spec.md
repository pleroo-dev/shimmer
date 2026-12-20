# sandbox-scenarios Specification

## Purpose

Defines a reproducible, directory-based sandbox scenario specification and multi-shell container runtime supporting both deterministic bug reproduction and interactive, self-verifying walkthroughs.

## Requirements

### Requirement: Semantic Scenario Directory Layout

A scenario directory SHALL support optional entries (`README.md`, `env`, `sources/`, `external/`, `target/`, `config/`, `state/`, `setup.sh`, `run.sh`, `verify.sh`) mapped into `HOME=/sandbox` without requiring hidden dotfiles in the scenario directory.

#### Scenario: Minimal bug reproduction directory

- **WHEN** a scenario directory contains only `sources/` and `run.sh`
- **THEN** the sandbox stages `sources/` into `/sandbox/sources/` and executes `run.sh` with all omitted entries treated as optional

#### Scenario: Semantic XDG directory mapping

- **WHEN** a scenario directory includes `target/`, `config/`, `state/`, and `external/`
- **THEN** they are staged into `/sandbox/.local/`, `/sandbox/.config/shimmer/`, `/sandbox/.local/state/shimmer/`, and `/sandbox/external/` with matching `XDG_*` variables exported

#### Scenario: Pre-flight setup hook execution

- **WHEN** a scenario directory includes `setup.sh`
- **THEN** the entrypoint executes `setup.sh` inside `/sandbox` before running `run.sh` or entering an interactive shell

### Requirement: Read-Only Mount Isolation and Ephemeral Staging

The sandbox entrypoint MUST copy any mounted `/scenario` directory into an ephemeral writable `/sandbox` directory preserving symlinks, so host mounts remain unmodified across runs.

#### Scenario: Preserving a read-only host mount

- **WHEN** a user runs the sandbox with `-v ./my-repro:/scenario:ro` and `shimmer` modifies `sources.list`, symlinks, or `manifest.tsv`
- **THEN** all mutations occur only inside `/sandbox` and the host directory remains untouched

#### Scenario: Deterministic state across repeated runs

- **WHEN** the same scenario is executed twice in separate `--rm` containers
- **THEN** each run starts from an identical clean copy of the scenario

### Requirement: Multi-Shell Build and Runtime Selection

`dockerfile.sandbox` SHALL build on `docker.io/alganet/shell-versions:all`, resolve default shell family and version build args against `/opt/shvr/manifest.txt`, export the resolved absolute `$SHELL` path, and support runtime `--shell` and `--version` overrides without rebuilding.

#### Scenario: Selecting default shell at build time

- **WHEN** `dockerfile.sandbox` is built with shell/version build args targeting latest `bash`, `dash`, `ksh`, or `zsh`
- **THEN** the resolved absolute binary path from `/opt/shvr/manifest.txt` becomes the image default shell

#### Scenario: Overriding shell at runtime without rebuild

- **WHEN** a user passes `--shell ksh` or `--shell bash --version 3.2` to `docker run`
- **THEN** the entrypoint switches to the matching binary from `/opt/shvr/manifest.txt` and exports its path as `SHELL`

#### Scenario: Rejecting unknown shell or version

- **WHEN** an invalid shell family or unmatched version prefix is supplied at build or runtime
- **THEN** resolution exits non-zero and prints matching available entries to stderr

### Requirement: Sandbox Execution Modes and Scenario Resolution

The entrypoint SHALL resolve scenarios in order (positional built-in name, mounted `/scenario`, or blank `/sandbox` with `/opt/shimmer/bin` on `PATH`) and support interactive, scripted, `--verify`, and `--list` modes.

#### Scenario: Interactive built-in scenario launch

- **WHEN** a built-in scenario without `run.sh` (or with `--interactive`) is invoked
- **THEN** the entrypoint stages `/sandbox`, prints `README.md` if present, and launches the selected shell in `/sandbox`

#### Scenario: Non-interactive verification mode

- **WHEN** `--verify` is passed for a scenario containing `verify.sh`
- **THEN** the entrypoint runs `setup.sh` (if present), `run.sh` (if present), and `verify.sh`, exiting with `verify.sh`'s status

#### Scenario: Post-run interactive inspection

- **WHEN** a scenario with `run.sh` is invoked with `--interactive`
- **THEN** the entrypoint runs `run.sh` and then drops into the selected shell in `/sandbox` so the user can inspect resulting symlinks and manifests

#### Scenario: Listing scenarios and shells

- **WHEN** `--list` is passed to the sandbox container
- **THEN** the entrypoint prints built-in scenario names and available shell families/versions without modifying state

### Requirement: Built-In Walkthrough Scenarios and Self-Testing

The sandbox image SHALL bundle four starter scenarios (`01-quickstart`, `02-collisions`, `03-refactor-overlay`, `04-manifest-and-debug`) aligned with the documentation tutorial and stage `/opt/shimmer/bin/shimmer` so both immediate CLI usage and self-hosting work out of the box. Scenario `04-manifest-and-debug` SHALL demonstrate `shimmer profile-load` with `SHIMMER_DEBUG_MODE=timed` and `SHIMMER_INTEGRITY_MODE=halt`.

#### Scenario: Verifying built-in walkthrough scenarios

- **WHEN** `--verify` runs against `01-quickstart`, `02-collisions`, `03-refactor-overlay`, and `04-manifest-and-debug`
- **THEN** each scenario exits zero with its expected symlink, warning, overlay, or `profile-load` integrity assertions satisfied

#### Scenario: Self-hosting shimmer inside scenarios

- **WHEN** a scenario runs `shimmer dir add /opt/shimmer`
- **THEN** `bin/shimmer` is linked into `/sandbox/.local/bin/shimmer` cleanly without requiring `profile.d/load-manifest.sh`

### Requirement: Modular Mise Sandbox Task Integration

Sandbox tasks SHALL be defined in `sandbox/tasks.toml` and included from `.mise.toml` via `[task_config] includes`, exposing `sandbox`, `sandbox:build`, `sandbox:list`, `sandbox:verify`, and per-scenario tasks directly through `mise run` without requiring `-E` or splitting existing tasks.

#### Scenario: Running a built-in scenario via mise

- **WHEN** a contributor runs `mise run sandbox:01-quickstart`
- **THEN** `mise` invokes the sandbox container for `01-quickstart` without requiring `-E sandbox`

#### Scenario: Verifying scenarios via mise

- **WHEN** a contributor runs `mise run sandbox:verify`
- **THEN** all built-in starter scenarios execute in `--verify` mode and must exit zero

#### Scenario: Preserving CI Docker build compatibility

- **WHEN** `mise run ci::docker:build` builds `dockerfile.ci`
- **THEN** the CI image build succeeds cleanly with `[task_config] includes` configured in `.mise.toml`
