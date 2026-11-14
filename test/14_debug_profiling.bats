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

@test "SHIMMER_DEBUG_MODE=time outputs single-line timing telemetry" {
  run sh -c '
    export SHIMMER_DEBUG_MODE=time
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh"
  '
  [ "$status" -eq 0 ]
  # Format: [<time>] [<hash>] profile.d/foo--some.lib
  [[ "$output" =~ "["[0-9]+.*"]" ]]
  [[ "$output" =~ "profile.d/foo--some.lib" ]]
}

@test "SHIMMER_DEBUG_MODE=stutter prompts and continues on Enter or Y" {
  run sh -c '
    export SHIMMER_DEBUG_MODE=stutter
    printf "y\ny\ny\n" | . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh"
  '
  [ "$status" -eq 0 ]
  [[ "$output" =~ "continue stutter? [Y]" ]]
  [[ "$output" =~ "profile.d/foo--some.lib" ]]
}

@test "SHIMMER_DEBUG_MODE=stutter cancels on non-Y response" {
  # Add another script to test cancellation midway
  mkdir -p "${SANDBOX}/zee/profile.d"
  printf 'export ZEE_LOADED=yes\n' > "${SANDBOX}/zee/profile.d/test.lib"
  ./shimmer/bin/shimmer

  run sh -c '
    export SHIMMER_DEBUG_MODE=stutter
    printf "n\n" | . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh" || exit 1
  '
  [ "$status" -ne 0 ]
  [[ "$output" =~ "continue stutter? [Y]" ]]
  [[ ! "$output" =~ "ZEE_LOADED" ]]
}
