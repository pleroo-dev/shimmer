#!/usr/bin/env bats

load ../test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "default apply mode creates links and compiles manifest" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  run ./bin/shimmer
  [ "$status" -eq 0 ]
  expected_pfx="${TEST_DIR##*/}-sandbox"
  [ -L "${TEST_DIR}/target/bin/foo-thang" ]
  [ -L "${TEST_DIR}/target/profile.d/50--${expected_pfx}--foo--some.lib" ]
  [ ! -e "${TEST_DIR}/target/profile.d/shimmer--load-manifest.sh" ]
  [ -f "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv" ]
  manifest_verify_snapshot "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"
}

@test "modal verbs apply, cksum, remove, rm, r are recognized" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  run ./bin/shimmer apply
  [ "$status" -eq 0 ]
  [ -L "${TEST_DIR}/target/bin/foo-thang" ]

  run ./bin/shimmer cksum
  [ "$status" -eq 0 ]
  [ -f "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv" ]
  manifest_verify_snapshot "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"

  run ./bin/shimmer rm
  [ "$status" -eq 0 ]
  [ ! -e "${TEST_DIR}/target/bin/foo-thang" ]

  run ./bin/shimmer apply
  [ "$status" -eq 0 ]
  [ -L "${TEST_DIR}/target/bin/foo-thang" ]

  run ./bin/shimmer r
  [ "$status" -eq 0 ]
  [ ! -e "${TEST_DIR}/target/bin/foo-thang" ]
}

@test "dual flag syntax works for options" {
  cd "${SANDBOX}"

  # --flag=value
  run ./bin/shimmer --mode=apply --target-dir="${TEST_DIR}/custom1" bin
  [ "$status" -eq 0 ]
  [ -d "${TEST_DIR}/custom1/bin" ]
  [ ! -d "${TEST_DIR}/custom1/profile.d" ]

  # --flag value
  run ./bin/shimmer --mode apply --target-dir "${TEST_DIR}/custom2" bin
  [ "$status" -eq 0 ]
  [ -d "${TEST_DIR}/custom2/bin" ]

  # -f value
  run ./bin/shimmer -m apply -t "${TEST_DIR}/custom3" bin
  [ "$status" -eq 0 ]
  [ -d "${TEST_DIR}/custom3/bin" ]
}

@test "a new relative target resolves correctly through a symlinked parent" {
  cd "${SANDBOX}"
  mkdir "${TEST_DIR}/physical"
  ln -s "${TEST_DIR}/physical" target-parent

  run "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer apply --target-dir=target-parent/new bin
  [ "$status" -eq 0 ]
  [ -L "${TEST_DIR}/physical/new/bin/foo-thang" ]
  [ "$(realpath "${TEST_DIR}/physical/new/bin/foo-thang")" = "${SANDBOX}/foo/bin/foo-thang" ]
}

@test "category operands follow options and restrict processing" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  run ./bin/shimmer --target-dir="${TEST_DIR}/target" bin
  [ "$status" -eq 0 ]
  [ -L "${TEST_DIR}/target/bin/foo-thang" ]
  [ ! -d "${TEST_DIR}/target/profile.d" ]
}

@test "option parsing terminates at first non-option argument" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  # bin is treated as first category, --mode=remove is treated as second category
  run ./bin/shimmer bin --mode=remove
  [ "$status" -eq 0 ]
  # Since --mode=remove was treated as category operand, mode remained 'apply'
  [ -L "${TEST_DIR}/target/bin/foo-thang" ]
}

@test "list mode and aliases display sorted package directory names" {
  cd "${SANDBOX}"

  run ./bin/shimmer list
  [ "$status" -eq 0 ]
  [[ "$output" =~ "bar" ]]
  [[ "$output" =~ "foo" ]]
  [[ "$output" =~ "zee" ]]
  [[ ! "$output" =~ "_ignore_dir" ]]
  [[ ! "$output" =~ ".hidden_pkg" ]]

  run ./bin/shimmer ls
  [ "$status" -eq 0 ]
  [ "$output" = "$(./bin/shimmer list)" ]

  run ./bin/shimmer l
  [ "$status" -eq 0 ]
  [ "$output" = "$(./bin/shimmer list)" ]

  run ./bin/shimmer --mode=list
  [ "$status" -eq 0 ]
  [ "$output" = "$(./bin/shimmer list)" ]
}

@test "--version and -V print embedded VERSION without touching target or state" {
  cd "${SANDBOX}"
  expected_version="shimmer $(cat "${REPO_ROOT}/VERSION")"
  export TARGET_DIR="${TEST_DIR}/nonexistent-target"
  export XDG_STATE_HOME="${TEST_DIR}/nonexistent-state"

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer --version
  [ "$status" -eq 0 ]
  [ "$output" = "${expected_version}" ]
  [ -z "$stderr" ]
  [ ! -e "${TARGET_DIR}" ]
  [ ! -e "${XDG_STATE_HOME}" ]

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer -V
  [ "$status" -eq 0 ]
  [ "$output" = "${expected_version}" ]
  [ -z "$stderr" ]
  [ ! -e "${TARGET_DIR}" ]
  [ ! -e "${XDG_STATE_HOME}" ]
}

@test "--help documents -V, --version option" {
  cd "${SANDBOX}"

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer --help
  [ "$status" -eq 0 ]
  [[ "$output" =~ "-V, --version" ]]
  [[ "$output" =~ "profile-load [FILTER...]" ]]
}

@test "profile-load and --mode=profile-load emit sourcing statements" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  ./bin/shimmer apply

  run "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer profile-load
  [ "$status" -eq 0 ]
  [[ "$output" == *". '${SANDBOX}/foo/profile.d/some.lib'"* ]]
  first="$output"

  run "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer --mode=profile-load
  [ "$status" -eq 0 ]
  [ "$output" = "$first" ]
}

@test "shimmer list treats wildcard category literally without globbing cwd" {
  cd "${SANDBOX}"
  touch "${SANDBOX}/bin"

  run "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer list '*'
  [ "$status" -eq 0 ]
  [[ "$output" != *"packages="* ]]
}
