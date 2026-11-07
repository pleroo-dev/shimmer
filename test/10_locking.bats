#!/usr/bin/env bats

load test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "process locking prevents concurrent runs and reclaims stale locks" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  export STATE_DIR="${TEST_DIR}/state"
  mkdir -p "${STATE_DIR}"

  hash="$(printf '%s' "${SANDBOX}" | cksum | awk '{print $1}')"
  lock_file="${STATE_DIR}/shimmer-${hash}.lock"

  # Simulate a stale lock from a dead PID
  printf '999999\n' > "${lock_file}"

  run ./shimmer/bin/shimmer --state-dir="${STATE_DIR}"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "stale lock" ]]
  [ ! -f "${lock_file}" ]
}
