#!/usr/bin/env bats

load ../../test_helper

setup() {
  common_setup
  source "${REPO_ROOT}/lib/log.sh"
  source "${REPO_ROOT}/lib/lock.sh"
}

teardown() {
  lock__release
  common_teardown
}

@test "lock__path derives lock filename from cksum of target dir" {
  expected_lock="$(lock__path "${TEST_DIR}/state" "/custom/target")"
  expected_cksum="$(printf '/custom/target' | cksum)"
  expected_cksum="${expected_cksum%% *}"
  [ "$expected_lock" = "${TEST_DIR}/state/shimmer-${expected_cksum}.lock" ]
}

@test "lock__acquire creates lock file with current PID and releases cleanly" {
  expected_lock="$(lock__path "${TEST_DIR}/state" "${TEST_DIR}/target")"
  lock__acquire "${TEST_DIR}/state" "${TEST_DIR}/target"
  [ -f "${expected_lock}" ]
  recorded_pid="$(cat "${expected_lock}")"
  [ "$recorded_pid" = "$$" ]

  lock__release
  [ ! -f "${expected_lock}" ]
}

@test "lock__acquire fails when active PID holds lock" {
  lock_path="$(lock__path "${TEST_DIR}/state" "${TEST_DIR}/target")"
  mkdir -p "${TEST_DIR}/state"
  # Use current process PID ($$) which is guaranteed alive
  echo "$$" > "${lock_path}"

  # Run in subshell so PID differs
  run --separate-stderr bash -c "
    source '${REPO_ROOT}/lib/log.sh'
    source '${REPO_ROOT}/lib/lock.sh'
    lock__acquire '${TEST_DIR}/state' '${TEST_DIR}/target'
  "
  [ "$status" -eq 1 ]
  [[ "$stderr" =~ "Active process" ]]
}

@test "lock__acquire reclaims stale lock when PID is dead" {
  lock_path="$(lock__path "${TEST_DIR}/state" "${TEST_DIR}/target")"
  mkdir -p "${TEST_DIR}/state"
  # PID 999999 is almost certainly non-existent
  echo "999999" > "${lock_path}"

  run --separate-stderr lock__acquire "${TEST_DIR}/state" "${TEST_DIR}/target"
  [ "$status" -eq 0 ]
  [[ "$stderr" =~ "Reclaiming stale lock" ]]
  [ -f "${lock_path}" ]
}
