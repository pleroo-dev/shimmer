#!/usr/bin/env bats

load test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "collision outputs warning to stderr identifying collided basename and packages" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  expected="Found multiple bin/bar-thang sources beneath ${SANDBOX}(bar zee). They have been linked as bar--bar-thang zee--bar-thang."
  [[ "$output" =~ "$expected" ]]
}
