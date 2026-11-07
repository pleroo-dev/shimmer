#!/usr/bin/env bats

load test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "profile.d symlinks are always prefixed with package name" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ -L "${TEST_DIR}/target/profile.d/foo--some.lib" ]
  [ -L "${TEST_DIR}/target/profile.d/bar--some.lib" ]
  [ -L "${TEST_DIR}/target/profile.d/zee--some.lib" ]
  [ ! -e "${TEST_DIR}/target/profile.d/some.lib" ]
}

@test "bin symlinks create unprefixed links for unique tools and namespaced links for collisions" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  # foo-thang and zee-thang are unique
  [ -L "${TEST_DIR}/target/bin/foo-thang" ]
  [ -L "${TEST_DIR}/target/bin/zee-thang" ]
  # bar-thang is in both bar and zee -> fallback to package prefixes
  [ -L "${TEST_DIR}/target/bin/bar--bar-thang" ]
  [ -L "${TEST_DIR}/target/bin/zee--bar-thang" ]
  [ ! -L "${TEST_DIR}/target/bin/bar-thang" ]
}
