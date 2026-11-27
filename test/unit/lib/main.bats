#!/usr/bin/env bats

load ../../test_helper

setup() {
  common_setup
  source "${REPO_ROOT}/lib/log.sh"
  source "${REPO_ROOT}/lib/lock.sh"
  source "${REPO_ROOT}/lib/source.sh"
  source "${REPO_ROOT}/lib/refactor.sh"
  source "${REPO_ROOT}/lib/opts.sh"
  source "${REPO_ROOT}/lib/link.sh"
  source "${REPO_ROOT}/lib/manifest.sh"
  source "${REPO_ROOT}/lib/main.sh"
}

teardown() {
  common_teardown
}

@test "main function runs list mode without acquiring process lock" {
  export TARGET_DIR="${TEST_DIR}/target"
  export STATE_DIR="${TEST_DIR}/state"
  mkdir -p "${TARGET_DIR}/bin" "${STATE_DIR}"

  run main list
  [ "$status" -eq 0 ]
  # No lock directory should have been created
  [ ! -d "${STATE_DIR}/shimmer-"*".lock.d" ]
}

@test "main function dispatches dir list without mutation lock" {
  export STATE_DIR="${TEST_DIR}/state"
  mkdir -p "${STATE_DIR}"

  run main dir list
  [ "$status" -eq 0 ]
  [ ! -d "${STATE_DIR}/shimmer-"*".lock.d" ]
}
