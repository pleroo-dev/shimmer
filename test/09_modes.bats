#!/usr/bin/env bats

load test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "--mode=remove prunes owned links and preserves external files and links" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  # First apply to create links
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ -L "${TEST_DIR}/target/bin/foo-thang" ]
  [ -L "${TEST_DIR}/target/profile.d/foo--some.lib" ]

  # Add an external regular file and external symlink
  printf 'external\n' > "${TEST_DIR}/target/bin/external-tool"
  mkdir -p "${TEST_DIR}/other"
  touch "${TEST_DIR}/other/unrelated"
  ln -s "${TEST_DIR}/other/unrelated" "${TEST_DIR}/target/bin/unrelated-link"

  # Run remove mode
  run ./shimmer/bin/shimmer --mode=remove
  [ "$status" -eq 0 ]

  # Owned links removed
  [ ! -e "${TEST_DIR}/target/bin/foo-thang" ]
  [ ! -e "${TEST_DIR}/target/profile.d/foo--some.lib" ]

  # External items preserved
  [ -f "${TEST_DIR}/target/bin/external-tool" ]
  [ -L "${TEST_DIR}/target/bin/unrelated-link" ]
}

@test "--mode=remove recompiles manifest to remove pruned links" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  # First apply to create links and manifest
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ -f "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv" ]
  run grep -E 'foo--some\.lib' "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"
  [ "$status" -eq 0 ]

  # Remove owned links
  run ./shimmer/bin/shimmer --mode=remove
  [ "$status" -eq 0 ]

  # Manifest should no longer contain removed items
  run grep -E 'foo--some\.lib' "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"
  [ "$status" -ne 0 ]
}

