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
