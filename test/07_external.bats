#!/usr/bin/env bats

load test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "preserves external regular file and links package as namespaced fallback" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  mkdir -p "${TEST_DIR}/target/bin"
  printf 'custom executable\n' > "${TEST_DIR}/target/bin/shimmer"

  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  linker_output="$output"

  [ ! -L "${TEST_DIR}/target/bin/shimmer" ]
  [ -f "${TEST_DIR}/target/bin/shimmer" ]
  content="$(cat "${TEST_DIR}/target/bin/shimmer")"
  [ "$content" = "custom executable" ]
  [ -L "${TEST_DIR}/target/bin/shimmer--shimmer" ]

  expected="Found multiple bin/shimmer sources beneath ${TEST_DIR}/target(external) and ${SANDBOX}(shimmer). Kept external bin/shimmer; linked source as shimmer--shimmer."
  [[ "$linker_output" =~ "$expected" ]]
}

@test "preserves external symlink pointing outside SOURCE_DIR and links package as namespaced fallback" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  mkdir -p "${TEST_DIR}/target/bin" "${TEST_DIR}/system-bin"
  touch "${TEST_DIR}/system-bin/foo-thang"
  ln -s "${TEST_DIR}/system-bin/foo-thang" "${TEST_DIR}/target/bin/foo-thang"

  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  linker_output="$output"

  [ -L "${TEST_DIR}/target/bin/foo-thang" ]
  link_target="$(realpath "${TEST_DIR}/target/bin/foo-thang")"
  [ "$link_target" = "${TEST_DIR}/system-bin/foo-thang" ]
  [ -L "${TEST_DIR}/target/bin/foo--foo-thang" ]

  expected="Found multiple bin/foo-thang sources beneath ${TEST_DIR}/target(external) and ${SANDBOX}(foo). Kept external bin/foo-thang; linked source as foo--foo-thang."
  [[ "$linker_output" =~ "$expected" ]]
}
