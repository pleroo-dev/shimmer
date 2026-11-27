# Tasks

## 1. CLI Option & Subcommand Parsing Resilience

- [x] 1.1 Update `opts__normalize` in `lib/opts.sh` to parse subcommands when `--mode=dir` is passed, and preserve quoted arguments in `CMD__DIR_REST`, verifying with `bats test/unit/lib/opts.bats`.
- [x] 1.2 Update `scripts/build.sh` to evaluate preserved quoted directory arguments via `CMD__DIR_REST` so paths containing spaces are preserved, verifying with tests in `test/integration/sources.bats`.
- [x] 1.3 Update `opts__normalize` in `lib/opts.sh` to reject positional arguments only if they match path patterns (`/*`, `./*`, `../*`, `~/*`), verifying with `bats test/unit/lib/opts.bats`.

## 2. Interactive Shell Environment Isolation

- [x] 2.1 Prefix all internal loop and temporary variables in `profile.d/load-manifest.sh` with `_shimmer_` and restrict final cleanup to `_shimmer_*` identifiers, verifying with `test/integration/04_manifest_loader.bats`.

## 3. Lean Hygiene & Dead Code Removal

- [x] 3.1 Remove unused `LOG__LEVEL_*` constants and `log__msg()` from `lib/log.sh`, updating `test/unit/lib/log.bats`.
- [x] 3.2 Remove unused `[aliases]` parsing and `source__resolve_all()` helper from `lib/source.sh`, updating `test/unit/lib/source.bats`.

## 4. Rebuild & Full Test Suite Verification

- [x] 4.1 Rebuild standalone binary via `scripts/build.sh`, format via `shfmt`, and verify the complete test suite passes via `bats -r test`.
