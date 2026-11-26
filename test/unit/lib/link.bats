#!/usr/bin/env bats

load ../../test_helper

setup() {
  common_setup
  source "${REPO_ROOT}/lib/log.sh"
  source "${REPO_ROOT}/lib/link.sh"
}

teardown() {
  common_teardown
}

@test "link__make_relative calculates relative paths accurately" {
  run link__make_relative "/a/b/target/bin" "/a/b/source/pkg/bin/tool"
  [ "$status" -eq 0 ]
  [ "$output" = "../../source/pkg/bin/tool" ]

  run link__make_relative "/home/user/.local/bin" "/home/user/.local/bin/nested/tool"
  [ "$status" -eq 0 ]
  [ "$output" = "nested/tool" ]
}

@test "link__apply links unique binaries and namespaced profile scripts" {
  run link__apply "${SANDBOX}" "${TEST_DIR}/target" "bin profile.d"
  [ "$status" -eq 0 ]

  # Unique binary foo-thang should link as bare name
  [ -L "${TEST_DIR}/target/bin/foo-thang" ]
  # profile.d files always link as namespaced
  [ -L "${TEST_DIR}/target/profile.d/foo--some.lib" ]
  [ -L "${TEST_DIR}/target/profile.d/bar--some.lib" ]
  [ -L "${TEST_DIR}/target/profile.d/zee--some.lib" ]
}

@test "link__apply falls back to namespaced links on binary collision" {
  run --separate-stderr link__apply "${SANDBOX}" "${TEST_DIR}/target" "bin"
  [ "$status" -eq 0 ]

  # bar-thang exists in both bar and zee -> should fall back to bar--bar-thang and zee--bar-thang
  [ ! -e "${TEST_DIR}/target/bin/bar-thang" ]
  [ -L "${TEST_DIR}/target/bin/bar--bar-thang" ]
  [ -L "${TEST_DIR}/target/bin/zee--bar-thang" ]
  # Collision warning emitted to stderr
  [[ "$stderr" =~ "Found multiple bin/bar-thang sources" ]]
}

@test "link__apply preserves external files and links incoming with prefix" {
  mkdir -p "${TEST_DIR}/target/bin"
  echo "external binary" > "${TEST_DIR}/target/bin/foo-thang"

  run --separate-stderr link__apply "${SANDBOX}" "${TEST_DIR}/target" "bin"
  [ "$status" -eq 0 ]

  # External file preserved
  [ -f "${TEST_DIR}/target/bin/foo-thang" ]
  [ "$(cat "${TEST_DIR}/target/bin/foo-thang")" = "external binary" ]
  # Incoming package file linked with prefix
  [ -L "${TEST_DIR}/target/bin/foo--foo-thang" ]
  # External collision warning emitted to stderr
  [[ "$stderr" =~ "Found multiple bin/foo-thang sources beneath" ]]
}

@test "link__remove prunes owned links and preserves external files" {
  link__apply "${SANDBOX}" "${TEST_DIR}/target" "bin profile.d"
  echo "external binary" > "${TEST_DIR}/target/bin/unmanaged"

  run link__remove "${SANDBOX}" "${TEST_DIR}/target" "bin profile.d"
  [ "$status" -eq 0 ]

  # Owned links removed
  [ ! -e "${TEST_DIR}/target/bin/foo-thang" ]
  [ ! -e "${TEST_DIR}/target/profile.d/foo--some.lib" ]
  # External unmanaged file preserved
  [ -f "${TEST_DIR}/target/bin/unmanaged" ]
}

@test "link__list emits configured sources with inline package directory names" {
  run link__list "${SANDBOX}" "bin profile.d"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "${SANDBOX} (sequence=50, prefix=-, packages=" ]]
  [[ "$output" =~ "bar" ]]
  [[ "$output" =~ "foo" ]]
  [[ "$output" =~ "zee" ]]
  [[ ! "$output" =~ "_ignore_dir" ]]
  [[ ! "$output" =~ ".hidden_pkg" ]]
}
