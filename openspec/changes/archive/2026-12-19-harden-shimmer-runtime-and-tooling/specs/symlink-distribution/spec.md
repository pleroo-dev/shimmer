# Spec Delta

## MODIFIED Requirements

### Requirement: Process Locking and Concurrency Control

Every mutating operation SHALL hold exclusive writer locks for all targets and persistent resources it changes or reads to compute its changes. Lock identity SHALL follow the canonical resource, not the spelling of the path or an unrelated target or state directory. Locks SHALL be released on normal exit and handled termination. A verified dead owner can be reclaimed only by one contender; an unknown or unproven owner MUST NOT be reclaimed automatically.

#### Scenario: Successful lock acquisition
- **WHEN** a mutating command runs with no conflicting writer
- **THEN** it acquires all required locks before reading mutable state used by the mutation and releases them at completion

#### Scenario: Active lock conflict
- **WHEN** another writer holds a needed lock, including one for the same target reached by a different path spelling
- **THEN** the contender reports the conflict to stderr and exits non-zero without changing protected resources

#### Scenario: Stale lock reclamation
- **WHEN** two contenders try to reclaim the same lock with a verified dead owner
- **THEN** only one can reclaim that generation, with a diagnostic, and neither can remove a successor's live lock

#### Scenario: Owner publication is incomplete
- **WHEN** a contender cannot verify a lock owner
- **THEN** it leaves the lock untouched and reports actionable recovery guidance without proceeding

### Requirement: Target Directory Configuration

The destination SHALL be chosen from the CLI option, then `SHIMMER_TARGET`, `LOCAL_PREFIX`, `TARGET_DIR`, and `${HOME}/.local`, in that order. The CLI SHALL use one absolute, canonical target identity for locking, destination planning, and relative link calculation.

#### Scenario: Default target directory
- **WHEN** no target overrides are set in the environment or options
- **THEN** symlinks are created under `${HOME}/.local`

#### Scenario: Target directory option override
- **WHEN** `--target-dir=/tmp/custom-target` is passed to `shimmer`
- **THEN** symlinks are created under `/tmp/custom-target`

#### Scenario: Relative target directory
- **WHEN** a relative target is supplied and does not yet exist
- **THEN** its links resolve to the intended source files and it shares lock identity with the equivalent absolute target

### Requirement: External Target Collision Coexistence

Shimmer MUST preserve external entries, including regular files, directories, and dangling symlinks whose ownership is unknown. For an external collision on a bare binary name, it SHALL use the existing package fallback and warn if that fallback is available. It MUST NOT use a fallback occupied by an external entry.

#### Scenario: Pre-existing external regular file or script
- **WHEN** a regular file exists at `${TARGET_DIR}/bin/shimmer` and the fallback is free
- **THEN** the file is preserved, the incoming source is linked as `shimmer--shimmer`, and stderr identifies the preserved entry and chosen name

#### Scenario: Pre-existing external symlink pointing outside SOURCE_DIR
- **WHEN** `${TARGET_DIR}/bin/tool` points outside all managed sources and the fallback is free
- **THEN** the existing symlink is preserved, the incoming source is linked as `${pkg}--tool`, and a warning is emitted

#### Scenario: Occupied fallback
- **WHEN** the generated fallback path is occupied by an external entry
- **THEN** apply exits non-zero with the conflicting path identified and leaves existing target entries unchanged

### Requirement: Orphaned Symlink Pruning

Apply SHALL prune obsolete symlinks only when ownership is supported by a configured source or an exact link-and-target match in a verified prior manifest bound to the current target. An entry with unknown ownership MUST remain unchanged. Pruning includes superseded managed names and SHALL occur only after the entire link plan has passed preflight.

#### Scenario: Pruning symlink when source or package is unconfigured
- **WHEN** a managed link points into a removed or deleted source and its ownership can still be established
- **THEN** apply removes the stale link

#### Scenario: Pruning a superseded link after a sequence or prefix change
- **WHEN** a managed profile receives a new name after a source setting changes
- **THEN** apply removes the previous link and creates the link with the new name

#### Scenario: Unrelated dangling symlink
- **WHEN** a stale-looking symlink points to a missing file and there is no ownership evidence
- **THEN** apply preserves the dangling symlink

## ADDED Requirements

### Requirement: Final Link Plan Preflight

Before pruning or installing links, the CLI SHALL validate every final destination after applying existing naming and fallback rules. It MUST reject conflicting sources that still resolve to the same destination and report that path and both sources. When configured source prefixes can disambiguate the conflict, the diagnostic SHALL mention `prefix=`.

#### Scenario: Equal fallback namespaces across roots
- **WHEN** distinct sources both lead to a final `bin/pkg--tool` destination
- **THEN** apply fails with both source paths named and neither prunes nor installs target links

### Requirement: Explicit Empty Refactor Category

Refactor SHALL reconcile a supplied category even if its directory is empty, applying the normal ownership and collision rules. Categories omitted from the invocation SHALL retain their existing overlay links.

#### Scenario: Emptying an overlay without touching an omitted category
- **WHEN** refactor is given an empty `bin` directory for an installed overlay but no `profile.d` directory
- **THEN** the overlay's owned binary links are pruned and its existing profile links are retained
