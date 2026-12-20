# Tasks

## 1. Version File, Bundling, and CLI `--version` Flag

- [x] 1.1 Create tracked `VERSION` file seeded with `1.202612.0` and update `scripts/build.sh` to validate `<CONTRACT>.<YYYYMM>.<N>` format (failing non-zero if missing or malformed) and emit `readonly SHIMMER_VERSION='<value>'` into the generated header, verifying `scripts/build.sh` succeeds and `shellcheck -s sh scripts/build.sh` passes.
- [x] 1.2 Add `-V` / `--version` flag handling (`shimmer ${SHIMMER_VERSION:-dev}`) via `gengetoptions` and document `-V, --version` in `opts__show_help` in `lib/opts.sh`, then rebuild `bin/shimmer` via `mise run build` and verify `shellcheck -s sh lib/opts.sh bin/shimmer` and `scripts/build.sh --check` pass.
- [x] 1.3 Add unit and integration tests for `--version`, `-V`, and help output in `test/unit/lib/opts.bats` and `test/integration/01_cli_modes.bats` (confirming exit 0, exact `shimmer <version>` output, and no lock/target mutations), verifying `bats test/unit/lib/opts.bats test/integration/01_cli_modes.bats` passes.

## 2. Contract+CalVer Calculator (`scripts/next-version.sh`)

- [x] 2.1 Implement POSIX `sh` script `scripts/next-version.sh` supporting `--last-tag`, `--date YYYYMM`, `--breaking`, and `--since-ref` to compute `v<CONTRACT>.<YYYYMM>.<N>`, detect `!:` / `BREAKING CHANGE:` / `BREAKING-CHANGE:` commits, and reject calendar regressions, verifying `shellcheck -s sh scripts/next-version.sh` and `shfmt -ln posix -i 2 -ci -d scripts/next-version.sh` pass.
- [x] 2.2 Add unit tests in `test/unit/scripts/next-version.bats` covering baseline (no prior tags), same-month increment, new-month reset, breaking bang header, breaking footer, explicit `--breaking` override, non-breaking preservation, and calendar regression error, verifying `bats test/unit/scripts/next-version.bats` passes.

## 3. Toolchain & Changelog Configuration

- [x] 3.1 Pin `git-cliff` in `.mise.toml` (removing the commented `pypi:calver` line), include `CHANGELOG.md` in the `lint:md` task, and add `release:version` and `release:changelog` helper tasks, verifying `mise install` resolves `git-cliff` on `PATH`.
- [x] 3.2 Add `cliff.toml` configured for Keep a Changelog sections compatible with `.markdownlint-cli2.yaml` (`MD024` siblings-only) and a `<!-- next-header -->` marker so `--unreleased --prepend CHANGELOG.md` preserves existing baseline entries.
- [x] 3.3 Generate the inaugural `CHANGELOG.md` entry for `v1.202612.0` directly via `git-cliff --tag v1.202612.0 -o CHANGELOG.md` from the refactored Conventional Commit milestone history, verifying `mise run lint:md` passes with zero issues and a dry-run `git-cliff --unreleased --strip header` succeeds cleanly.

## 4. GitHub Actions CI & Release Workflows

- [x] 4.1 Add a Conventional Commit PR title check job to `.github/workflows/ci.yml` triggered on `pull_request` (`opened`, `edited`, `synchronize`, `reopened`) targeting `main`, verifying valid workflow YAML syntax.
- [x] 4.2 Create `.github/workflows/release.yml` with `prepare-release-pr` (non-release pushes to `main` and `workflow_dispatch`: compute next version, update `VERSION`, rebuild `bin/shimmer`, prepend `CHANGELOG.md`, run `mise run ci`, open/update `release/next` PR with optional `RELEASE_PR_TOKEN` fallback to `GITHUB_TOKEN`) and `publish-release` (merged `chore(release): v*` commits: fail-safe tag existence check, `mise run ci:all` gate, annotated `git tag -a`, `SHA256SUMS` generation, and `gh release create` attaching `bin/shimmer`, `profile.d/load-manifest.sh`, and `SHA256SUMS`).
- [x] 4.3 Document the Contract+CalVer scheme, squash-merge Conventional Commit PR expectations (while allowing `WIP` commits on feature branches), Release-PR workflow, and `shimmer --version` in `CONTRIBUTING.md` and `README.md`, verifying `mise run lint:md` passes.

## 5. End-to-End Integration Verification

- [x] 5.1 Run `mise run ci` and `openspec validate ci-release-automation --strict` to confirm `shfmt`, `shellcheck`, `markdownlint-cli2` (including `CHANGELOG.md`), `scripts/build.sh --check`, all Bats unit/integration suites, and strict OpenSpec validation pass with zero warnings or errors.
- [x] 5.2 Run `mise run ci:all` where Docker is available to confirm the multi-shell container matrix passes with the embedded version and release tooling in place.

## Workflow follow-up

- Review and perform the one-time force-push of the refactored history to `origin/main` (`git push --force-with-lease`), land this change, create and push annotated baseline tag `v1.202612.0`, and publish the inaugural GitHub Release.
- Remove the local backup branch `wip-backup/mark-laptop.local` once the refactored history is pushed and verified.
- Archive `ci-release-automation` via `openspec-archive-change` once implementation and review are complete.
