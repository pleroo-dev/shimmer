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

  hash="$(printf '%s' "${TARGET_DIR}" | cksum)"
  hash="${hash%% *}"
  lock_file="${STATE_DIR}/shimmer-${hash}.lock"

  # Simulate a stale lock from a dead PID
  printf '999999\n' > "${lock_file}"

  run ./shimmer/bin/shimmer --state-dir="${STATE_DIR}"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "stale lock" ]]
  [ ! -f "${lock_file}" ]
}

@test "stale lock with active unrelated recycled PID is reclaimed" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  export STATE_DIR="${TEST_DIR}/state"
  mkdir -p "${STATE_DIR}"

  hash="$(printf '%s' "${TARGET_DIR}" | cksum)"
  hash="${hash%% *}"
  lock_file="${STATE_DIR}/shimmer-${hash}.lock"

  # Start an unrelated background process (sleep)
  sleep 10 &
  other_pid="$!"

  # Write the unrelated active PID into the lock file
  printf '%s\n' "$other_pid" > "${lock_file}"

  run ./shimmer/bin/shimmer --state-dir="${STATE_DIR}"
  kill "$other_pid" 2>/dev/null || true
  wait "$other_pid" 2>/dev/null || true

  [ "$status" -eq 0 ]
  [[ "$output" =~ "stale lock" ]]
}

@test "process locking prevents concurrent runs across different source dirs for same target dir" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  export STATE_DIR="${TEST_DIR}/state"
  mkdir -p "${STATE_DIR}"

  hash="$(printf '%s' "${TARGET_DIR}" | cksum)"
  hash="${hash%% *}"
  lock_file="${STATE_DIR}/shimmer-${hash}.lock"

  # Start a background process representing an active shimmer instance
  bash -c 'exec -a shimmer sleep 10' &
  active_pid="$!"
  printf '%s\n' "$active_pid" > "${lock_file}"

  mkdir -p "${TEST_DIR}/other_source/pkg/bin"
  run ./shimmer/bin/shimmer --source-dir="${TEST_DIR}/other_source" --state-dir="${STATE_DIR}"
  kill "$active_pid" 2>/dev/null || true
  wait "$active_pid" 2>/dev/null || true

  [ "$status" -ne 0 ]
  [[ "$output" =~ "shimmer is already running" ]]
}

