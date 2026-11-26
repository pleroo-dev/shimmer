# Tasks

## 1. Refactor Module Implementation (lib/refactor.sh)

- [x] 1.1 Implement `lib/refactor.sh` providing `refactor__create_overlay` to build relative symlink trees under `${XDG_CONFIG_HOME}/shimmer/refactor/<as>/`, using `link__make_relative` to guarantee pure POSIX relative symlinks without `ln -r`
- [x] 1.2 Implement category payload parsing in `refactor__parse_items` supporting comma-separated tokens, repeated flags, direct directory expansion, and inline `FILE:alias` command renaming
- [x] 1.3 Create unit tests in `test/unit/lib/refactor.bats` verifying overlay generation, directory ingestion, relative link resolution, and inline alias renaming

## 2. CLI Options and Command Dispatch (lib/opts.sh & scripts/build.sh)

- [x] 2.1 Update `lib/opts.sh` to parse the `refactor` operational mode, `--as` (shorthand `-a`), `--bin` (shorthand `-b`), and `--profile` (shorthand `-p`)
- [x] 2.2 Update `scripts/build.sh` to bundle `lib/refactor.sh` into `bin/shimmer` and dispatch the `refactor` command
- [x] 2.3 Update unit tests in `test/unit/lib/opts.bats` verifying option parsing for `refactor` and its flags

## 3. Sources Integration and Automated Reconciliation

- [x] 3.1 Implement automated registration of generated overlay paths into `${XDG_CONFIG_HOME}/shimmer/sources.list` with `path=<path> as=<name>`, followed by automatic `apply` execution
- [x] 3.2 Create integration tests in `test/integration/refactor_overlay.bats` verifying end-to-end refactoring of external directories, `sources.list` registration, and target symlink creation in `${TARGET_DIR}`

## 4. Documentation and CI Verification

- [x] 4.1 Update `README.md` documenting `shimmer refactor`, `--as` identity, category options, directory ingestion, and command aliasing with realistic examples
- [x] 4.2 Execute `mise run ci` and verify that ShellCheck, shfmt, markdownlint, all Bats unit and integration tests, and strict OpenSpec validation pass
