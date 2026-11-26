# Tasks

## 1. Source Persistence Module (lib/source.sh)

- [x] 1.1 Implement `lib/source.sh` with `source__read`, `source__add`, `source__remove`, `source__list`, and `source__resolve_all` supporting `${XDG_CONFIG_HOME}/shimmer/sources.list` (and legacy fallback), parsing `[sources]` and `[aliases]`, with `path=`, `sequence=`, and `prefix=` attributes, tilde expansion, and missing directory resilience
- [x] 1.2 Create unit tests in `test/unit/lib/source.bats` verifying source file reading, comment/blank line handling, attribute parsing, idempotent addition, removal, and tilde expansion

## 2. CLI Options and Subcommand Dispatch (lib/opts.sh)

- [x] 2.1 Update `lib/opts.sh` to parse `dir add` (alias `dir a`), `dir remove` (aliases `dir rm`, `dir r`), and `list` (aliases `ls`, `l`, and `dir list`), rejecting bare positional directory operands with guidance toward `shimmer dir add`
- [x] 2.2 Update unit tests in `test/unit/lib/opts.bats` verifying parsing of `dir` subcommands, `list` aliases, and rejection of bare positional directory arguments

## 3. Multi-Source Traversal and Linking (lib/link.sh & scripts/build.sh)

- [x] 3.1 Update `scripts/build.sh` to bundle `lib/source.sh` into `bin/shimmer`
- [x] 3.2 Update `lib/link.sh` to iterate active sources sorted by sequence number, applying optional `prefix` attributes to symlink names, and emitting warnings for missing directories
- [x] 3.3 Create integration tests in `test/integration/sources.bats` verifying multi-source traversal, sequence ordering, prefixing, idempotent addition, and removal

## 4. Runtime Integrity and Loader Enhancements (lib/manifest.sh & profile.d/load-manifest.sh)

- [x] 4.1 Update `lib/manifest.sh` to prepend the commented column header `#type\treal_path\tspec_data\tlink_path` to `manifest.tsv`
- [x] 4.2 Update `profile.d/load-manifest.sh` to sort verified profile scripts using `sort -Vf` on `link_path`
- [x] 4.3 Add eval stream mode (`SHIMMER_OUTPUT=eval` or direct execution) in `profile.d/load-manifest.sh` emitting verified `. "$real_path"` commands in sorted order
- [x] 4.4 Implement isolated subshell hook evaluation for `SHIMMER_PROFILE_PRE_COMMAND` and `SHIMMER_PROFILE_POST_COMMAND` with runtime context variables
- [x] 4.5 Implement strict session teardown unsetting all `_shimmer_*` internal functions and scratch variables upon completion or exit
- [x] 4.6 Implement `lib/debug/path-delta.sh` to calculate and emit compact `~PATH` summaries reporting added, removed, and reordered `$PATH` entries
- [x] 4.7 Create integration tests in `test/integration/eval_stream.bats` and `test/integration/path_delta.bats` verifying eval stream, hook execution, teardown, and path delta reporting

## 5. End-to-End Verification and Documentation

- [x] 5.1 Update `README.md` documenting `sources.list`, `shimmer dir` subcommands, `shimmer list`, and profile loader eval stream features
- [x] 5.2 Execute `mise run ci` and verify ShellCheck, shfmt, markdownlint, Bats unit/integration tests, and strict OpenSpec validation pass with zero errors
