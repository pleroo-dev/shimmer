#!/usr/bin/env bats

load ../test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "resource locks are released on exit" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  run ./bin/shimmer apply
  [ "$status" -eq 0 ]

  [ ! -d "${TEST_DIR}/.target.shimmer-lock.d" ]
  [ ! -d "${XDG_CONFIG_HOME}/shimmer/.sources.list.shimmer-lock.d" ]
  [ ! -d "${XDG_STATE_HOME}/shimmer/.manifest.tsv.shimmer-lock.d" ]
}

@test "a relative target alias contends with a canonical target lock" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  lock_dir="${TEST_DIR}/.target.shimmer-lock.d"
  ln -s "${TEST_DIR}" alias

  mkdir -p "${lock_dir}"
  echo "$$" > "${lock_dir}/pid"

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer apply --target-dir=alias/target
  [ "$status" -ne 0 ]
  [[ "$stderr" =~ "Active process" ]]
}

@test "different targets contend over a shared registry" {
  cd "${SANDBOX}"
  lock_dir="${XDG_CONFIG_HOME}/shimmer/.sources.list.shimmer-lock.d"
  mkdir -p "${lock_dir}"
  echo "$$" > "${lock_dir}/pid"

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer apply --target-dir="${TEST_DIR}/other"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"${lock_dir}"* ]]
  [ ! -d "${TEST_DIR}/other" ]
  [ ! -d "${TEST_DIR}/.other.shimmer-lock.d" ]
}

@test "ownerless locks are preserved, with recovery guidance" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  lock_dir="${TEST_DIR}/.target.shimmer-lock.d"
  mkdir -p "${lock_dir}"

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer apply
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"Unknown lock owner"* ]]
  [ -d "${lock_dir}" ]
}

@test "legacy registries and overlays serialize their own writers" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  legacy_lock="${XDG_STATE_HOME}/shimmer/.sources.list.shimmer-lock.d"
  mkdir -p "${legacy_lock}"
  printf '%s\n' "$$" > "${legacy_lock}/pid"
  printf '%s\n' "${SANDBOX}" > "${XDG_STATE_HOME}/shimmer/sources.list"
  run --separate-stderr ./bin/shimmer apply
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"${legacy_lock}"* ]]
  [ ! -e "${legacy_lock}.guard" ]
  rm "${legacy_lock}/pid"
  rmdir "${legacy_lock}"

  overlay_lock="${XDG_CONFIG_HOME}/shimmer/refactor/.demo.shimmer-lock.d"
  mkdir -p "${overlay_lock}"
  printf '%s\n' "$$" > "${overlay_lock}/pid"
  run --separate-stderr ./bin/shimmer refactor --as=demo --bin="${SANDBOX}/foo/bin"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"${overlay_lock}"* ]]
  [ ! -e "${XDG_CONFIG_HOME}/shimmer/refactor/demo" ]
}

@test "concurrent contenders reclaim a dead owner at most once" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  lock_dir="${TEST_DIR}/.target.shimmer-lock.d"
  mkdir -p "${lock_dir}"
  echo "2147483647" > "${lock_dir}/pid"

  "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer apply 3>&- >"${TEST_DIR}/first" 2>&1 &
  first=$!
  "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer apply 3>&- >"${TEST_DIR}/second" 2>&1 &
  second=$!
  first_status=0
  second_status=0
  wait "$first" || first_status=$?
  wait "$second" || second_status=$?
  if [ "$first_status" -ne 0 ] && [ "$second_status" -ne 0 ]; then
    cat "${TEST_DIR}/first" "${TEST_DIR}/second"
    return 1
  fi
  [ "$(cat "${TEST_DIR}/first" "${TEST_DIR}/second" | grep -c 'Reclaiming stale lock')" -eq 1 ]
  [ ! -d "${lock_dir}" ]
}
