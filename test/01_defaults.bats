#!/usr/bin/env bats

load test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "target directory defaults to HOME/.local" {
  cd "${SANDBOX}"
  unset TARGET_DIR LOCAL_PREFIX SHIMMER_TARGET
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ -d "${HOME}/.local/bin" ]
  [ -d "${HOME}/.local/profile.d" ]
}

@test "target directory respects SHIMMER_TARGET override" {
  cd "${SANDBOX}"
  export SHIMMER_TARGET="${TEST_DIR}/custom-target"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ -d "${TEST_DIR}/custom-target/bin" ]
}

@test "target directory option --target-dir overrides environment" {
  cd "${SANDBOX}"
  export SHIMMER_TARGET="${TEST_DIR}/env-target"
  run ./shimmer/bin/shimmer --target-dir="${TEST_DIR}/flag-target"
  [ "$status" -eq 0 ]
  [ -d "${TEST_DIR}/flag-target/bin" ]
}
