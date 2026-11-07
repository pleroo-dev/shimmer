#!/usr/bin/env bats

load test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "package discovery ignores hidden and leading underscore directories" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ ! -e "${TEST_DIR}/target/bin/ignored-tool" ]
  [ ! -e "${TEST_DIR}/target/bin/_ignore_dir--ignored-tool" ]
  [ ! -e "${TEST_DIR}/target/bin/hidden-tool" ]
  [ ! -e "${TEST_DIR}/target/bin/.hidden_pkg--hidden-tool" ]
}
