#!/usr/bin/env bats

load test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "strict POSIX option precedence before category operands" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer --mode=apply --target-dir="${TEST_DIR}/custom" bin
  [ "$status" -eq 0 ]
  [ -d "${TEST_DIR}/custom/bin" ]
  [ ! -d "${TEST_DIR}/custom/profile.d" ]
}

@test "--help and -h display usage documentation and exit 0" {
  cd "${SANDBOX}"

  run ./shimmer/bin/shimmer --help
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Usage: shimmer [OPTIONS] [CATEGORIES...]" ]]
  [[ "$output" =~ "Session Integrity Modes" ]]
  [[ "$output" =~ "Startup Debugging & Profiling" ]]
  [[ "$output" =~ "stutter" ]]

  run ./shimmer/bin/shimmer -h
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Usage: shimmer [OPTIONS] [CATEGORIES...]" ]]
}

@test "option --max-hash precedes category operands" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer --max-hash=524288 bin
  [ "$status" -eq 0 ]
  [ -f "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv" ]
}

@test "option --target-dir with relative non-existent directory creates links without hanging" {
  cd "${SANDBOX}"
  unset TARGET_DIR
  run timeout 3s ./shimmer/bin/shimmer --target-dir=rel-target bin
  [ "$status" -eq 0 ]
  [ -d "rel-target/bin" ]
  [ -L "rel-target/bin/foo-thang" ]
  rm -rf rel-target
}
