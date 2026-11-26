#!/usr/bin/env bats

load ../test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "process lock is acquired atomically in state directory and released on exit" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  run ./bin/shimmer apply
  [ "$status" -eq 0 ]

  expected_cksum="$(printf '%s' "${TARGET_DIR}" | cksum)"
  expected_cksum="${expected_cksum%% *}"
  lock_file="${TEST_DIR}/home/.local/state/shimmer-${expected_cksum}.lock"

  # Lock should be cleanly removed upon termination
  [ ! -f "${lock_file}" ]
}

@test "concurrent invocation halts when active lock is held" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  expected_cksum="$(printf '%s' "${TARGET_DIR}" | cksum)"
  expected_cksum="${expected_cksum%% *}"
  lock_file="${TEST_DIR}/home/.local/state/shimmer-${expected_cksum}.lock"

  mkdir -p "${TEST_DIR}/home/.local/state"
  echo "$$" > "${lock_file}"

  run --separate-stderr ./bin/shimmer apply
  [ "$status" -ne 0 ]
  [[ "$stderr" =~ "Active process" ]]
}

@test "stale lock file is reclaimed when PID is dead" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  expected_cksum="$(printf '%s' "${TARGET_DIR}" | cksum)"
  expected_cksum="${expected_cksum%% *}"
  lock_file="${TEST_DIR}/home/.local/state/shimmer-${expected_cksum}.lock"

  mkdir -p "${TEST_DIR}/home/.local/state"
  echo "999999" > "${lock_file}"

  run --separate-stderr ./bin/shimmer apply
  [ "$status" -eq 0 ]
  [[ "$stderr" =~ "Reclaiming stale lock" ]]
}
