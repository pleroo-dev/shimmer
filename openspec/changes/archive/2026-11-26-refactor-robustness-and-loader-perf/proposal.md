# Proposal

## Why

Following the ponytail audit of Shimmer, three reliability and performance items were identified:
1. `refactor__parse_items` splits items using `IFS=',' set -- ${_payload}` unquoted, word-splitting arguments containing spaces into nonexistent file paths.
2. `refactor__create_overlay` does not clean previous overlay category directories (`${_overlay_dir}/bin` and `${_overlay_dir}/profile.d`), causing stale or deleted symlinks to linger in user search paths across refactor updates.
3. `load-manifest.sh` executes an external `stat` probe (`stat -c '%Y:%s' /`) on every single shell startup to detect BSD vs GNU `stat` flag syntax, adding unnecessary process fork overhead to shell startup.

Resolving these issues hardens refactor overlay generation against spaces and stale links, and streamlines shell startup time by caching or streamlining `stat` capability detection.

## What Changes

- Update `refactor__parse_items` in `lib/refactor.sh` to parse comma-separated items without unquoted word-splitting, safely preserving paths containing whitespace.
- Update `refactor__create_overlay` in `lib/refactor.sh` to remove and recreate `${_overlay_dir}/bin` and `${_overlay_dir}/profile.d` before populating symlinks, ensuring removed or renamed entries do not linger as stale symlinks.
- Optimize BSD/GNU `stat` format determination in `profile.d/load-manifest.sh` to eliminate per-session external `stat` probe forks, caching the flag/format or avoiding redundant execution during shell startup.
- Add regression tests covering paths with spaces in `shimmer refactor` and verification of stale symlink pruning upon overlay updates.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `symlink-distribution`: Clarify that overlay generation under `refactor` mode isolates and cleans overlay category directories and preserves paths containing spaces.
- `runtime-integrity`: Clarify that `load-manifest.sh` minimizes startup subprocess overhead when determining timestamp and size metadata flags.

## Impact

- **Affected code**: `lib/refactor.sh`, `profile.d/load-manifest.sh`, `scripts/build.sh`, `test/integration/`, `test/unit/lib/refactor.bats`.
- **Performance**: Eliminates an external process fork from interactive and non-interactive shell startup.
- **Reliability**: Eliminates path corruption when refactoring packages located in directories with spaces, and prevents orphaned overlay links.
