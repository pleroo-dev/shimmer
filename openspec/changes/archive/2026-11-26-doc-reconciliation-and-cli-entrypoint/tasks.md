# Tasks

## 1. Extract `lib/main.sh` and Update Build Script

- [x] 1.1 Create `lib/main.sh` defining `main()`, update `scripts/build.sh` to bundle `lib/main.sh` and invoke `main "$@"`, and verify with `bats test/unit/lib/main.bats`.

## 2. Reconcile Documentation

- [x] 2.1 Update `README.md` to remove `[aliases]` references, document `.lock.d` directory locks, and describe `path-delta.sh` usage.

## 3. Build & Verify

- [x] 3.1 Rebuild standalone binary with `scripts/build.sh`, run `shfmt` and `shellcheck`, and verify complete test suite passes via `bats -r test/`.
