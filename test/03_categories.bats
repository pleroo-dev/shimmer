#!/usr/bin/env bats

load test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "category traversal defaults to bin and profile.d" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  unset SHIMMER_CATEGORIES SHIMMER_SUBDIRS LINKER_SUBDIRS
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ -d "${TEST_DIR}/target/bin" ]
  [ -d "${TEST_DIR}/target/profile.d" ]
}

@test "category traversal respects SHIMMER_CATEGORIES environment variable" {
  cd "${SANDBOX}"
  mkdir -p "${SANDBOX}/foo/share"
  touch "${SANDBOX}/foo/share/test.txt"
  export TARGET_DIR="${TEST_DIR}/target"
  export SHIMMER_CATEGORIES="share"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ -d "${TEST_DIR}/target/share" ]
  [ ! -d "${TEST_DIR}/target/bin" ]
}

@test "category traversal positional parameters take precedence over environment" {
  cd "${SANDBOX}"
  mkdir -p "${SANDBOX}/foo/extra"
  touch "${SANDBOX}/foo/extra/data.txt"
  export TARGET_DIR="${TEST_DIR}/target"
  export SHIMMER_CATEGORIES="profile.d"
  run ./shimmer/bin/shimmer extra
  [ "$status" -eq 0 ]
  [ -d "${TEST_DIR}/target/extra" ]
  [ ! -d "${TEST_DIR}/target/profile.d" ]
}
