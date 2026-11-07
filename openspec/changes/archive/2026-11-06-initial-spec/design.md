# Design: Initial Architecture for Shimmer

## Context

See `proposal.md` for background and motivation. The `shimmer` utility is
designed as a pure POSIX shell utility using standard Unix stream processing for
collision detection, non-destructive coexistence with external files, process
locking, and removal operations, with a reproducible developer environment
configured via `mise`.

## Goals / Non-Goals

**Goals:**

- Provide a robust, POSIX-compliant implementation of `shimmer` that runs under
  `/bin/sh` without syntax extensions.
- Use `test` instead of `[` or `[[` for all conditional statements.
- Support strict POSIX option grammar where options (`--mode`, `--source-dir`,
  `--target-dir`, `--state-dir`) precede positional category arguments.
- Support `--mode=apply` for linking and `--mode=remove` for safely pruning
  managed symlinks.
- Provide atomic process locking via `${state_dir}/shimmer-<HASH>.lock` using
  POSIX `cksum`.
- Detect binary collisions accurately and fall back to `${pkg}--${basename}`
  with clear warnings on `stderr`.
- Preserve external files and external symlinks non-destructively.
- Define an automated test and lint workflow using `mise` containing
  `bats-core`, `shellcheck`, `shfmt`, and `markdownlint-cli2`.

**Non-Goals:**

- Cross-machine state synchronization or remote repository package retrieval.
- Re-implementing GNU coreutils relative path calculations if GNU `ln -s -r` is
  accessible.

## Decisions

### Decision 1: POSIX Stream Processing for Duplicate Detection

Instead of Bash associative arrays, `shimmer` uses standard Unix pipeline tools
(`find`, `sort`, `uniq`, `awk`) in a two-pass approach for categories where
collisions need namespacing (`bin`):

1. **Pass 1 (Detection)**: Scan candidate files in the category across all valid
   packages, extract file basenames, and determine which basenames appear more
   than once using `sort | uniq -d`.
2. **Pass 2 (Symlink Creation)**: Iterate over candidate files. If a file's
   basename exists in the duplicate list, use `${pkg}--${basename}` and append
   the collision to a warning buffer. If unique, use `${basename}`.
   Collisions emit a post-loop warning formatted as:
   `Found multiple <subdir>/<basename> sources beneath`
   `${SOURCE_DIR}(<pkgs>). They have been linked as <links>.`

*Alternative considered:* One-pass linking with last-wins clobbering.
*Rejected:* Overwrites executables unpredictably based on directory iteration
order.

### Decision 2: Combined Parameter Resolution for Categories

Categories (`subdirs`) are resolved cleanly in POSIX:

```sh
if test "$#" -gt 0; then
  categories="$*"
else
  categories="${SHIMMER_CATEGORIES:-${SHIMMER_SUBDIRS:-bin profile.d}}"
fi
```

This avoids named arrays while preserving intuitive CLI behavior
(`shimmer bin profile.d` or `SHIMMER_CATEGORIES="bin" shimmer`).

### Decision 3: Package Directory Filtering

Candidate packages are discovered by inspecting immediate subdirectories of
`SOURCE_DIR`, filtering out directory names matching `.*` or `_*`. This ensures
`.git`, `.gemini`, `openspec`, and scratch directories like `_` are never
treated as packages.

### Decision 4: Mise-Driven Tooling Environment

Configure `.mise.toml` to manage tool versions and project tasks:

- `bats-core`: Runs unit and integration test assertions.
- `shellcheck`: Static analysis enforcing POSIX `sh` compliance
  (`shellcheck -s sh shimmer/bin/shimmer`).
- `shfmt`: Formats shell scripts to consistent POSIX standards
  (`shfmt -ln posix -i 2 -ci`).
- `markdownlint-cli2`: Lints `README.md` and all OpenSpec markdown documentation
  (`openspec/**/*.md`).

### Decision 5: Self-Hosting Path Resolution

When canonicalizing the script path (`THIS="$(realpath "$0")"`), `shimmer`
detects if it is invoked from within a `bin/` directory matching
`*/bin/shimmer`:

```sh
case "$THIS" in
  */bin/shimmer)
    SOURCE_DIR="$(cd "${THIS%/*}/../.." && pwd)"
    ;;
  *)
    SOURCE_DIR="${THIS%/*}"
    ;;
esac
```

This enables `shimmer` to live in `shimmer/bin/shimmer` as a first-class package,
self-symlink into `$TARGET_DIR/bin/shimmer`, and execute from anywhere in `$PATH`
while automatically resolving the source repository root.

### Decision 6: External Target Collision Coexistence

Before creating a symlink at `${target_subdir}/${link_name}`, `shimmer`
inspects the destination:

- If an item exists and is a symlink resolving to a path inside `SOURCE_DIR`, it
  is a previously managed link and is updated idempotently.
- If an item exists as a regular file, directory, or external symlink pointing
  outside `SOURCE_DIR`, `shimmer` preserves the external item unmodified,
  creates the package link as `${pkg}--${basename}`, and emits an external
  collision warning to `stderr`:
  `Found multiple <cat>/<basename> sources beneath ${TARGET_DIR}(external)`
  `and ${SOURCE_DIR}(<pkg>). Kept external <cat>/<basename>; linked source as`
  `<pkg>--<basename>.`

### Decision 7: Strict POSIX Option Parsing and Grammar (Path 2)

Options strictly precede positional category operands:

```sh
while test "$#" -gt 0; do
  case "$1" in
    --mode=*) mode="${1#*=}"; shift ;;
    --mode) mode="$2"; shift 2 ;;
    --source-dir=*) SOURCE_DIR="${1#*=}"; shift ;;
    --source-dir) SOURCE_DIR="$2"; shift 2 ;;
    --target-dir=*) TARGET_DIR="${1#*=}"; shift ;;
    --target-dir) TARGET_DIR="$2"; shift 2 ;;
    --state-dir=*) STATE_DIR="${1#*=}"; shift ;;
    --state-dir) STATE_DIR="$2"; shift 2 ;;
    --) shift; break ;;
    -*) printf 'Unknown option: %s\n' "$1" >&2; exit 1 ;;
    *) break ;;
  esac
done
```

Once the first non-option argument is reached, all remaining arguments are
treated as positional categories.

### Decision 8: Process Locking via POSIX cksum and Atomic Traps

To protect against concurrent modification, `shimmer` derives a lock filename
from `SOURCE_DIR` using standard POSIX `cksum`:

```sh
hash="$(printf '%s' "$SOURCE_DIR" | cksum | awk '{print $1}')"
lock_file="${STATE_DIR}/shimmer-${hash}.lock"
```

The lock file is created using `( set -C; printf '%s\n' "$$" > "$lock_file" )`.
If the file exists, the PID inside is checked with `kill -0 "$pid"`. If the
process is dead, the stale lock is reclaimed. Automatic release is registered
with `trap 'rm -f "$lock_file"' EXIT INT TERM HUP`.

### Decision 9: Removal Mode (action_remove)

When `--mode=remove` is requested, `shimmer` skips package scanning and iterates
over the target categories:

1. For each entry in `${TARGET_DIR}/${subdir}/*`:
2. Test if the entry is a symlink (`test -L "$entry"`).
3. Check if its canonical target resolves inside `SOURCE_DIR`.
4. If it points into `SOURCE_DIR`, delete the symlink (`rm -v "$entry"`).
5. All external files, external symlinks, and other repositories' symlinks are
   untouched.

## Risks / Trade-offs

- **Dependency on `ln -r`:** Standard POSIX `ln` does not define `-r`
  (relative symlinks), which is provided by GNU coreutils.
  → *Mitigation:* Document coreutils requirement in README and verify presence
  in Bats tests.
- **Spaces in package or filenames:** POSIX pipelines separating paths by
  newlines require careful handling.
  → *Mitigation:* Enforce IFS newline handling in `while read` loops and quote
  path expansions.

## Migration Plan

1. Rename script and repository directory from `linker/bin/linker` to
   `shimmer/bin/shimmer`.
2. Update `.mise.toml` with pinned dev tools targeting `shimmer/bin/shimmer`.
3. Add Bats test cases in `test/shimmer.bats` verifying option parsing, apply
   mode, remove mode, process locking, and external collision handling.
4. Update `README.md` and verify with `markdownlint-cli2`.
