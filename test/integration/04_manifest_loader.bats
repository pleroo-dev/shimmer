#!/usr/bin/env bats

load ../test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "clean session startup sources profile scripts when manifest matches cksum" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  # Add marker variable to foo--some.lib
  echo 'export FOO_LOADED="yes"' >> "${SANDBOX}/foo/profile.d/some.lib"
  ./bin/shimmer cksum

  run bash -c "
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    source '${SANDBOX}/profile.d/load-manifest.sh'
    echo \"FOO=\$FOO_LOADED\"
  "
  [ "$status" -eq 0 ]
  [[ "$output" =~ "FOO=yes" ]]
}

@test "tampering with manifest halts session startup immediately" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  # Tamper with manifest.tsv without updating manifest.cksum
  echo "P	/malicious	0:0:0	profile.d/bad" >> "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"

  run --separate-stderr bash -c "
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    source '${SANDBOX}/profile.d/load-manifest.sh'
  "
  [ "$status" -ne 0 ]
  [[ "$stderr" =~ "CRITICAL INTEGRITY TAMPER" ]]
}

@test "integrity mode halt aborts when profile script is modified" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  # Modify source file behind manifest
  echo 'echo "tampered"' >> "${SANDBOX}/foo/profile.d/some.lib"

  run --separate-stderr bash -c "
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    export SHIMMER_INTEGRITY_MODE=halt
    source '${SANDBOX}/profile.d/load-manifest.sh'
  "
  [ "$status" -ne 0 ]
  [[ "$stderr" =~ "Integrity mismatch on profile.d/foo--some.lib" ]]
}

@test "integrity mode auto-update updates manifest in CI session" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  # Modify source file
  echo 'echo "updated in ci"' >> "${SANDBOX}/foo/profile.d/some.lib"

  run --separate-stderr bash -c "
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    export SHIMMER_INTEGRITY_MODE=auto-update
    export SHIMMER_CI=1
    source '${SANDBOX}/profile.d/load-manifest.sh'
  "
  [ "$status" -eq 0 ]
  [[ "$stderr" =~ "Integrity mismatch detected and updated" ]]

  # Check that manifest was updated and matches new cksum
  ck="$(cksum "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv")"
  ck="${ck%% *}"
  recorded_ck="$(cat "${TEST_DIR}/home/.local/state/shimmer/manifest.cksum")"
  [ "$ck" = "$recorded_ck" ]
}

@test "debug telemetry outputs time duration when SHIMMER_DEBUG_MODE=timed" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  run bash -c "
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    export SHIMMER_DEBUG_MODE=timed
    source '${SANDBOX}/profile.d/load-manifest.sh'
  "
  [ "$status" -eq 0 ]
  [[ "$output" =~ \[[0-9]+.*s\]\ \[[0-9a-fA-F]+\]\ profile\.d/ ]]
  [[ "$output" =~ \[[0-9]+.*s\ cksum\]\ \[[0-9]+.*s\ load\]\ \[[0-9]+.*s\ total\] ]]

  # Also test legacy alias 'time'
  run bash -c "
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    export SHIMMER_DEBUG_MODE=time
    source '${SANDBOX}/profile.d/load-manifest.sh'
  "
  [ "$status" -eq 0 ]
  [[ "$output" =~ \[[0-9]+.*s\]\ \[[0-9a-fA-F]+\]\ profile\.d/ ]]
  [[ "$output" =~ \[[0-9]+.*s\ cksum\]\ \[[0-9]+.*s\ load\]\ \[[0-9]+.*s\ total\] ]]
}
