# Spec Delta

## Purpose

Manages non-invasive source refactoring by generating relative symlink overlays under `${XDG_CONFIG_HOME}/shimmer/refactor/<as>/`, supporting `--as` source identification, direct file and directory ingestion for `bin` and `profile.d`, inline command renaming, and automated reconciliation into Shimmer sources.

## ADDED Requirements

### Requirement: Non-Invasive Source Refactoring and Overlay Generation

The CLI SHALL support `shimmer refactor` to adapt external repositories or directories into Shimmer without mutating the source filesystem. It SHALL create an overlay directory at `${XDG_CONFIG_HOME:-${HOME}/.config}/shimmer/refactor/<as>/` containing category subdirectories (`bin` and `profile.d`) populated with relative symlinks pointing to target files.

#### Scenario: Refactoring external files into overlay
- **WHEN** `shimmer refactor --as my-tools --bin /path/to/script.sh` is executed
- **THEN** an overlay is created at `${XDG_CONFIG_HOME}/shimmer/refactor/my-tools/bin/script.sh` as a relative symlink to `/path/to/script.sh`, leaving the source directory unmodified

#### Scenario: Creating profile.d overlay
- **WHEN** `shimmer refactor --as my-tools --profile /path/to/env.sh` is executed
- **THEN** an overlay is created at `${XDG_CONFIG_HOME}/shimmer/refactor/my-tools/profile.d/env.sh` as a relative symlink to `/path/to/env.sh`

### Requirement: Universal As Namespace Identification

The `refactor` command SHALL require or infer a namespace identity specified via `--as <name>` (or `-a <name>`, or `as=<name>`). When `--as` is omitted, the namespace SHALL be inferred from the Git repository root directory basename or the immediate parent directory. The identity SHALL define the overlay directory name and the source prefix.

#### Scenario: Explicit namespace via --as flag
- **WHEN** `shimmer refactor --as iterm-utils --bin /path/to/imgcat` is executed
- **THEN** the overlay is created under `${XDG_CONFIG_HOME}/shimmer/refactor/iterm-utils`

#### Scenario: Namespace inference from Git repository root
- **WHEN** `shimmer refactor --bin /path/to/my-repo/tool` is executed inside a Git repository named `my-repo` without `--as`
- **THEN** the namespace is automatically inferred as `my-repo`

### Requirement: Category Payload Ingestion and Directory Expansion

The CLI SHALL support `--bin` (and `-b`) and `--profile` (and `-p`) options accepting comma-separated lists (`--bin f1,f2`) and repeated flags (`--bin f1 --bin f2`). When an operand resolves to a directory, all files contained within that directory SHALL be ingested into the specified category.

#### Scenario: Ingesting comma-separated files
- **WHEN** `shimmer refactor --as tools --bin /path/tool1,/path/tool2` is executed
- **THEN** both `tool1` and `tool2` are linked under the overlay `bin/` directory

#### Scenario: Ingesting a directory directly
- **WHEN** `shimmer refactor --as iterm-utils --bin /Applications/iTerm.app/Contents/Resources/utilities` is executed
- **THEN** all files inside the utilities directory are discovered and linked into the overlay `bin/` directory

### Requirement: Inline Command Renaming via Alias Syntax

The CLI SHALL support per-file command renaming using `FILE:alias` syntax for `--bin` and `--profile` operands. The resulting symlink in the overlay category SHALL use the specified alias as its filename.

#### Scenario: Renaming an executable during refactor
- **WHEN** `shimmer refactor --as devops --bin /path/deploy-helper.sh:deploy` is executed
- **THEN** the overlay link is created at `${XDG_CONFIG_HOME}/shimmer/refactor/devops/bin/deploy` pointing to `deploy-helper.sh`

#### Scenario: Renaming a profile script during refactor
- **WHEN** `shimmer refactor --as devops --profile /path/env.bash:10-env.sh` is executed
- **THEN** the overlay link is created at `${XDG_CONFIG_HOME}/shimmer/refactor/devops/profile.d/10-env.sh` pointing to `env.bash`

### Requirement: Automated Overlay Registration and Reconciliation

After creating or updating an overlay tree, the CLI SHALL automatically register the overlay directory into `${XDG_CONFIG_HOME}/shimmer/sources.list` with `path=<overlay_path> as=<as_name>` if not already present, and execute apply mode to synchronize target symlinks and update `manifest.tsv`.

#### Scenario: Auto-registering refactor overlay in sources.list
- **WHEN** `shimmer refactor --as my-tools --bin /path/tool` completes successfully
- **THEN** `${XDG_CONFIG_HOME}/shimmer/sources.list` contains an entry for the overlay with `as=my-tools`, and apply mode runs immediately
