#!/usr/bin/env bats

load test_helper

setup() {
  common_setup
  export TARGET_DIR="${TEST_DIR}/target"
  cd "${SANDBOX}"
  run ./shimmer/bin/shimmer
}

teardown() {
  common_teardown
}

@test "auto-update degrades to warn in non-interactive session without CI flag" {
  printf '\nexport TEST_UNAUTH=bad\n' >> "${SANDBOX}/foo/profile.d/some.lib"

  # Run in non-interactive subshell without TTY (stdin from /dev/null) and CI unset
  run sh -c '
    unset SHIMMER_CI CI
    export SHIMMER_INTEGRITY_MODE=auto-update
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh"
  ' < /dev/null

  [ "$status" -eq 0 ]
  # Output reflects warn mode, not auto-update
  [[ "$output" =~ "Integrity mismatch detected:" ]]
  [[ ! "$output" =~ "detected and updated" ]]

  # Second run still sees mismatch because manifest.tsv was NOT updated
  run sh -c '
    unset SHIMMER_CI CI
    export SHIMMER_INTEGRITY_MODE=warn
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh"
  ' < /dev/null

  [ "$status" -eq 0 ]
  [[ "$output" =~ "Integrity mismatch detected:" ]]
}

@test "auto-update updates hashes when SHIMMER_CI=1 even without TTY" {
  printf '\nexport TEST_AUTH=good\n' >> "${SANDBOX}/foo/profile.d/some.lib"

  run sh -c '
    export SHIMMER_CI=1
    export SHIMMER_INTEGRITY_MODE=auto-update
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh"
  ' < /dev/null

  [ "$status" -eq 0 ]
  [[ "$output" =~ "Integrity mismatch detected and updated:" ]]

  # Subsequent run sees no mismatch
  run sh -c '
    export SHIMMER_INTEGRITY_MODE=warn
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh"
  ' < /dev/null

  [ "$status" -eq 0 ]
  [[ ! "$output" =~ "Integrity mismatch detected:" ]]
}
