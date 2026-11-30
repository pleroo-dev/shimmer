# Design

## Context

See `proposal.md` for motivation. Today, Shimmer's modular libraries have three gaps between source metadata and `profile.d` symlink execution:

1. `source__read` (`lib/source.sh`) emits `-` for omitted prefixes in `[sources]` entries (while legacy flat `sources.list` entries emit `${_canon##*/}`), and `_link__get_sources` (`lib/link.sh`) emits `50\t-` without the `has_custom_pfx` flag for single-directory fallbacks.
2. `link__apply` (`lib/link.sh`) sorts `_configured_sources` by `_source_seq` but drops `_source_seq` and `_source_custom` when constructing `_candidate_files`. As a result, `profile.d` symlinks lack sequence prefixes and sort alphabetically by package name rather than by `sequence` during `load-manifest.sh` startup.
3. Orphan pruning in `link__apply` retains any existing symlink whose resolved target matches a candidate file `_f`, even when the symlink's basename differs from the newly computed `_link_name`. Meanwhile, `manifest__compile` (`lib/manifest.sh`) scans `profile.d/*` in raw shell glob order without deduplicating identical `_real_tgt` paths.

## Goals / Non-Goals

**Goals:**
- Compute a deterministic `<parent>-<source_basename>` default prefix for every source without an explicit `prefix=`/`as=` override, while preserving `_source_custom` (`0` vs `1`) across all source resolution paths.
- Format `profile.d` symlinks as `{padded_seq}--{prefix}--{package}--{basename}` (and `{padded_seq}--{prefix}--{basename}` for root-level sources), keeping `shimmer--load-manifest.sh` exempt.
- Reconcile and prune superseded symlink names during `link__apply` while leaving `bin` unique-command linking unchanged for defaulted prefixes.
- Deduplicate `profile.d` canonical targets in `sort -Vf` order with `log__warn` diagnostics in `manifest__compile`, plus a runtime seen-target guard in `profile.d/load-manifest.sh`.

**Non-Goals:**
- Changing `bin` collision resolution rules or switching `bin` symlinks to suffix notation.
- Modifying `sources.list` on disk when computing default prefixes at read time.
- Introducing non-POSIX shell constructs, arrays, or external runtime dependencies.

## Decisions

### Decision 1: Derive Default `{prefix}` as `<parent>-<source_basename>` with Explicit Custom Flag

*Rationale*: Computing `_default_pfx` from canonical `_s_canon` using pure POSIX parameter expansion (`_parent="${_s_canon%/*}"`, `_parent_base="${_parent##*/}"`, `_base="${_s_canon##*/}"`, yielding `${_parent_base}-${_base}` when `_parent_base` is non-empty, or `${_base}` when parent is `/`) avoids external process forks, eliminates optional-slot branching in `profile.d`, and avoids generic folder-name collisions (such as `/work/pkgs` vs `/personal/pkgs`). Carrying `_source_custom` (`1` when `prefix=`/`P=`/`as=`/`a=` was explicitly provided, `0` when defaulted) into `_link__get_sources` and `link__apply` ensures `bin/` only forces `${_pfx}--...` namespacing when `_source_custom` is `1`, preserving bare `${basename}` links for standard unprefixed sources.

*Alternatives considered*:
- Defaulting to `<source_basename>` alone: Collides when multiple repositories use generic directory names like `pkgs` or `tools`.
- Querying `git rev-parse` during `source__read`: Adds subprocess overhead on every invocation and behaves inconsistently outside Git repositories.

### Decision 2: Containment-Ordered `profile.d` Template with Root-Level Deduplication and Loader Exemption

*Rationale*: Formatting `profile.d` symlinks as `{padded_seq}--{prefix}--{package}--{basename}` mirrors filesystem containment (`sequence -> source -> package -> script`), groups scripts from the same source together within a sequence bucket, and makes both `sort -f` and `sort -Vf` honor `sequence=` deterministically. Dynamic zero-padding computes `max_seq` across `_configured_sources` and sets width to `max(2, ${#_max_seq})` (`%02d` for `0..99`, `%03d` for `100..999`, etc.). When a candidate originates directly from `<source_root>/profile.d/<file>` (tracked via an explicit `_is_root=1` field rather than fragile name equality), `{package}` is omitted (`{padded_seq}--{prefix}--{basename}`) because no package subdirectory exists—cleanly handling `shimmer refactor --as=<name>` overlays without `iterm--iterm` stuttering. Finally, `load-manifest.sh` is explicitly matched first and always linked as `shimmer--load-manifest.sh` so user `.bashrc`/`.zshrc` startup snippets remain invariant.

*Alternatives considered*:
- Package-first `{padded_seq}--{package}--{prefix}--{basename}`: Splits scripts from the same source root across different alphabetical positions within a sequence bucket.
- Suffixing optional tokens (`{padded_seq}--{package}--{basename}--{prefix}`): Strips trailing `.sh` file extensions when a suffix is present and adds conditional formatting rules unnecessary once `{prefix}` always has a default.

### Decision 3: Two-Layer Protection Against Duplicate Profile Loads (Apply-Time Pruning + Compile/Load Deduplication)

*Rationale*: Relying solely on `sort -Vf` deduplication leaves a subtle trap when a user *raises* a source's sequence (e.g., `sequence=10` to `sequence=80`): if the old `10--...` symlink remains in `profile.d/`, `sort -Vf` visits `10--...` first and skips the new `80--...` link. Conversely, relying solely on `link__apply` pruning does not catch duplicate targets across overlapping sources (e.g., a `refactor` overlay and a `dir` source pointing to the same file) or `shimmer cksum` runs with manual symlinks. Combining both solves every case:
1. **`link__apply` exact-pair reconciliation**: Compute the full desired `(link_name, target_file, rel_src)` plan before mutating `${_tgt_subdir}`, prune any owned symlink whose `(existing_name, dest_target)` pair is not in the desired plan, and then create desired links.
2. **`manifest__compile` `sort -Vf` deduplication + `log__warn`**: Sort `profile.d` symlinks with `sort -Vf` (fallback `sort -f`) on `link_path` before emitting `P` rows. Track seen `_real_tgt` paths in a newline-delimited accumulator; on a repeat `_real_tgt`, emit `log__warn "Skipping duplicate profile.d target ${_real_tgt} via ${_rel_name} (already registered)"` and omit the duplicate row from `manifest.tsv`.
3. **`load-manifest.sh` seen-target guard**: Track sourced `_shimmer_target` paths in `_shimmer_seen_targets` (cleaned up on teardown) so even hand-crafted or legacy manifests cannot source the same canonical file twice in one startup pass.

*Alternatives considered*:
- Logging duplicate warnings inside `load-manifest.sh` on every shell startup: Produces noisy `stderr` output on every interactive terminal session instead of once during `shimmer apply` / `shimmer cksum`.

## Risks / Trade-offs

- **[Risk] Existing tests and user setups expecting `profile.d/{pkg}--{basename}`** → *Mitigation*: Update unit and integration Bats assertions to expect `{padded_seq}--{prefix}--{pkg}--{basename}` (and `{padded_seq}--{prefix}--{basename}` for `refactor` overlays); `link__apply` automatically prunes old `{pkg}--{basename}` owned links on first run.
- **[Risk] Root-level package detection colliding when a sub-package shares the source root's directory name** (e.g., `/opt/shimmer/shimmer/profile.d/foo.sh`) → *Mitigation*: Record an explicit `_is_root` flag (`1` for `<source_root>/<cat>/*`, `0` for `<source_root>/<pkg>/<cat>/*`) in `_candidate_files` instead of inferring root status from `_p = ${_root##*/}`.
- **[Risk] Platforms lacking GNU/BSD `sort -V` in `manifest__compile`** → *Mitigation*: Mirror `load-manifest.sh`'s capability check (`printf 'a\n' | sort -V >/dev/null 2>&1`) and fall back to `sort -f`; zero-padded sequences ensure identical primary sequence ordering under both `sort -Vf` and `sort -f`.

## Migration Plan

1. Implement default `<parent>-<source_basename>` prefix resolution and `_source_custom` propagation in `lib/source.sh` and `_link__get_sources` in `lib/link.sh`.
2. Update `link__apply` in `lib/link.sh` to compute dynamic sequence padding, generate desired links first, prune superseded owned symlink names, and format `profile.d` vs `bin` links using `_is_root` and `_source_custom`.
3. Update `manifest__compile` in `lib/manifest.sh` and `profile.d/load-manifest.sh` with `sort -Vf` ordering and duplicate `real_path` skipping/logging.
4. Rebuild `bin/shimmer` via `mise run build`, update `README.md` and Bats suites, and verify with `mise run ci`.
