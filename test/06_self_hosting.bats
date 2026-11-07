#!/usr/bin/env bats

load test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "self-hosting path resolution and self-linking" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ -L "${TEST_DIR}/target/bin/shimmer" ]
  cd "${TEST_DIR}"
  run "${TEST_DIR}/target/bin/shimmer"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "${SANDBOX}" ]]
}
