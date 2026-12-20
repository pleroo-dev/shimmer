#!/usr/bin/env bats

load ../../test_helper

setup() {
  common_setup
  NEXT_VER="${REPO_ROOT}/scripts/next-version.sh"
  SH_BIN="${SHIMMER_TEST_SHELL:-sh}"
  cd "${TEST_DIR}"
}

teardown() {
  common_teardown
}

init_test_repo() {
  command -v git >/dev/null 2>&1 || skip "git not installed"
  git_dir="${TEST_DIR}/repo"
  mkdir -p "${git_dir}"
  cd "${git_dir}"
  git init -q
  git config user.name "Test User"
  git config user.email "test@example.com"
  printf 'init\n' >README.md
  git add README.md
  git commit -q -m "feat: baseline"
  git tag -a v1.202612.0 -m "Release v1.202612.0"
}

@test "baseline release with no prior tags emits v1.<YYYYMM>.0" {
  run --separate-stderr "${SH_BIN}" "${NEXT_VER}" --last-tag "" --date 202612
  [ "$status" -eq 0 ]
  [ "$output" = "v1.202612.0" ]
  [ -z "$stderr" ]

  run --separate-stderr "${SH_BIN}" "${NEXT_VER}" --last-tag "" --date 202612 --bare
  [ "$status" -eq 0 ]
  [ "$output" = "1.202612.0" ]
}

@test "same-month non-breaking release increments counter" {
  init_test_repo
  git commit --allow-empty -q -m "fix: keep the current contract"

  run --separate-stderr "${SH_BIN}" "${NEXT_VER}" --last-tag v1.202612.0 --date 202612
  [ "$status" -eq 0 ]
  [ "$output" = "v1.202612.1" ]
  [ -z "$stderr" ]
}

@test "new calendar month resets counter to 0" {
  run --separate-stderr "${SH_BIN}" "${NEXT_VER}" --last-tag v1.202612.1 --date 202701
  [ "$status" -eq 0 ]
  [ "$output" = "v1.202701.0" ]
  [ -z "$stderr" ]
}

@test "explicit --breaking override increments contract and resets counter" {
  run --separate-stderr "${SH_BIN}" "${NEXT_VER}" --last-tag v1.202612.1 --date 202703 --breaking
  [ "$status" -eq 0 ]
  [ "$output" = "v2.202703.0" ]

  run --separate-stderr "${SH_BIN}" "${NEXT_VER}" --last-tag v1.202612.1 --date 202612 --breaking
  [ "$status" -eq 0 ]
  [ "$output" = "v2.202612.0" ]
}

@test "calendar regression exits non-zero with diagnostic" {
  run --separate-stderr "${SH_BIN}" "${NEXT_VER}" --last-tag v1.202612.0 --date 202611
  [ "$status" -ne 0 ]
  [[ "$stderr" =~ "calendar regression" ]]
}

@test "malformed --date or --last-tag exits non-zero" {
  run --separate-stderr "${SH_BIN}" "${NEXT_VER}" --last-tag "" --date 202613
  [ "$status" -ne 0 ]
  [[ "$stderr" =~ "invalid --date" ]]

  run --separate-stderr "${SH_BIN}" "${NEXT_VER}" --last-tag 1.202612.0 --date 202612
  [ "$status" -ne 0 ]
  [[ "$stderr" =~ "invalid --last-tag" ]]

  run --separate-stderr "${SH_BIN}" "${NEXT_VER}" --last-tag v1.202612.01 --date 202612
  [ "$status" -ne 0 ]
  [[ "$stderr" =~ "invalid --last-tag" ]]
}

@test "bang commit header triggers breaking contract bump" {
  init_test_repo
  printf 'break\n' >>README.md
  git add README.md
  git commit -q -m "feat!: change manifest format"

  run --separate-stderr "${SH_BIN}" "${NEXT_VER}" --last-tag v1.202612.0 --date 202612
  [ "$status" -eq 0 ]
  [ "$output" = "v2.202612.0" ]
}

@test "BREAKING CHANGE and BREAKING-CHANGE footers trigger breaking bump" {
  init_test_repo
  printf 'footer1\n' >>README.md
  git add README.md
  git commit -q -m "feat(manifest): update header" -m "BREAKING CHANGE: drops sidecar format"

  run --separate-stderr "${SH_BIN}" "${NEXT_VER}" --date 202612 --since-ref v1.202612.0
  [ "$status" -eq 0 ]
  [ "$output" = "v2.202612.0" ]

  git tag -a v2.202612.0 -m "Release v2.202612.0"
  printf 'footer2\n' >>README.md
  git add README.md
  git commit -q -m "refactor: rename flag" -m "BREAKING-CHANGE: removed --legacy"

  run --separate-stderr "${SH_BIN}" "${NEXT_VER}" --date 202612
  [ "$status" -eq 0 ]
  [ "$output" = "v3.202612.0" ]
}

@test "non-breaking commits preserve contract epoch" {
  init_test_repo
  printf 'fix\n' >>README.md
  git add README.md
  git commit -q -m "fix(lock): guard stale pid reclamation"
  printf 'feat\n' >>README.md
  git add README.md
  git commit -q -m "feat: add version flag"

  run --separate-stderr "${SH_BIN}" "${NEXT_VER}" --date 202612
  [ "$status" -eq 0 ]
  [ "$output" = "v1.202612.1" ]
}

@test "release info reports the base and ignores changes outside the supplied mainline" {
  init_test_repo
  git commit --allow-empty -q -m "fix: mainline change"
  git branch mainline
  git commit --allow-empty -q -m "feat!: candidate-only change"

  run --separate-stderr "${SH_BIN}" "${NEXT_VER}" --date 202612 --release-info mainline
  [ "$status" -eq 0 ]
  [ "$output" = $'v1.202612.0\nv1.202612.1' ]

  run --separate-stderr "${SH_BIN}" "${NEXT_VER}" --date 202612
  [ "$status" -eq 0 ]
  [ "$output" = "v2.202612.0" ]
}
