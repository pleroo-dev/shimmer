#!/usr/bin/env bats

load ../../test_helper

setup() {
  command -v git >/dev/null 2>&1 || skip "git not installed"
  common_setup
  mkdir -p "${TEST_DIR}/release/scripts"
  cd "${TEST_DIR}/release"
  cp "${REPO_ROOT}/scripts/"{build,next-version,release-check}.sh scripts/
  cp -R "${REPO_ROOT}/lib" lib
  git init -q
  git config user.name "Test User"
  git config user.email "test@example.com"
  git commit --allow-empty -q -m 'feat: baseline'
  git tag -a v1.202612.0 -m 'Release v1.202612.0'
  git commit --allow-empty -q -m 'fix: non-breaking change'
  git branch mainline
}

teardown() {
  common_teardown
}

prepare_candidate() {
  printf '%s\n' "$1" >VERSION
  printf '# Changelog\n\n## [v%s] - 2026-12-20\n' "$1" >CHANGELOG.md
  scripts/build.sh
}

check_release() {
  "${SHIMMER_TEST_SHELL:-sh}" scripts/release-check.sh --mainline mainline --date 202612 "$@"
}

@test "checks a matching candidate without modifying the checkout or refs" {
  prepare_candidate 1.202612.1
  git add scripts lib VERSION CHANGELOG.md bin/shimmer
  git commit -q -m 'chore(release): v1.202612.1'
  refs="$(git show-ref)"
  run --separate-stderr check_release --title 'chore(release): v1.202612.1'
  [ "$status" -eq 0 ]
  [[ "$output" == *'Base tag: v1.202612.0'*'Expected tag: v1.202612.1'* ]]
  [ -z "$(git status --porcelain --untracked-files=all)" ]
  [ "$(git show-ref)" = "$refs" ]
}

@test "reports title, version, newest changelog entry, and bundle mismatches" {
  prepare_candidate 1.202612.0
  printf '%s\n' 1.202612.2 >VERSION
  printf '\n## [v1.202612.1] - 2026-12-20\n' >>CHANGELOG.md
  stale_bundle="$(cat bin/shimmer)"
  run --separate-stderr check_release --title 'chore(release): v1.202612.2'
  [ "$status" -eq 1 ]
  [[ "$stderr" == *'Release PR title must be "chore(release): v1.202612.1"'* ]]
  [[ "$stderr" == *'VERSION must contain only "1.202612.1"'* ]]
  [[ "$stderr" == *'newest CHANGELOG.md release entry must be [v1.202612.1]'* ]]
  [[ "$stderr" == *'bin/shimmer is stale'* ]]
  [ "$(cat bin/shimmer)" = "$stale_bundle" ]
}

@test "untagged history requires explicit baseline intent" {
  git tag -d v1.202612.0
  prepare_candidate 1.202612.0
  run --separate-stderr check_release --title 'chore(release): v1.202612.0'
  [ "$status" -ne 0 ]
  [[ "$stderr" == *'fetch tags, or pass --baseline'* ]]

  run --separate-stderr check_release --baseline --title 'chore(release): v1.202612.0'
  [ "$status" -eq 0 ]
  [[ "$output" == *'Base tag: none'* ]]
}

@test "rejects shallow history and a release tag outside mainline" {
  git -c protocol.file.allow=always clone -q --depth 1 --branch mainline "file://${PWD}" "${TEST_DIR}/shallow"
  cp -R scripts "${TEST_DIR}/shallow/"
  (
    cd "${TEST_DIR}/shallow"
    run --separate-stderr check_release --title 'chore(release): v1.202612.1'
    [ "$status" -ne 0 ]
    [[ "$stderr" == *'unshallow the checkout and fetch tags'* ]]
  )

  git commit --allow-empty -q -m 'fix: candidate-only change'
  git tag -a v1.202612.1 -m 'Tag outside mainline'
  run --separate-stderr check_release --title 'chore(release): v1.202612.2'
  [ "$status" -ne 0 ]
  [[ "$stderr" == *'not in the supplied mainline history'* ]]
}

@test "replays an explicit breaking override on non-breaking mainline history" {
  prepare_candidate 2.202612.0
  run --separate-stderr check_release --title 'chore(release): v2.202612.0' --breaking
  [ "$status" -eq 0 ]
  [[ "$output" == *'Expected tag: v2.202612.0'* ]]
}
