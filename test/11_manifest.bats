#!/usr/bin/env bats

load test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "apply mode automatically compiles manifest.tsv and links load-manifest.sh" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]

  # Loader is linked to target profile.d
  [ -L "${TEST_DIR}/target/profile.d/shimmer--load-manifest.sh" ]

  # State manifest files exist
  [ -f "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv" ]
  [ -f "${TEST_DIR}/home/.local/state/shimmer/manifest.hash" ]

  # Manifest contains profile.d and bin records, but excludes load-manifest.sh
  run grep -E '^P[[:space:]]' "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"
  [ "$status" -eq 0 ]
  run grep -E '^B[[:space:]]' "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"
  [ "$status" -eq 0 ]
  run grep -E 'load-manifest\.sh' "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"
  [ "$status" -ne 0 ]
}

@test "snapshot mode compiles manifest.tsv without modifying symlinks" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  rm -f "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"

  run ./shimmer/bin/shimmer --mode=snapshot
  [ "$status" -eq 0 ]
  [ -f "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv" ]
}

@test "manifest records checksum for small files and omits checksum when exceeding --max-hash" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  # Populate profile script with content
  printf 'export FOO_LOADED=1\n' > "${SANDBOX}/foo/profile.d/some.lib"

  # Normal run with default max-hash (small test files record checksum)
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  run grep -E '^P[[:space:]].*[0-9]+:[0-9]+:[0-9]+[[:space:]]' "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"
  [ "$status" -eq 0 ]

  # Run with --max-hash=0 (forces checksum omission on all files > 0 bytes)
  run ./shimmer/bin/shimmer --mode=snapshot --max-hash=0
  [ "$status" -eq 0 ]
  run grep -E '^P[[:space:]].*[0-9]+:[0-9]+:[[:space:]]' "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"
  [ "$status" -eq 0 ]
}

@test "manifest excludes external files and symlinks outside source-dir" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  mkdir -p "${TEST_DIR}/target/bin" "${TEST_DIR}/target/profile.d"
  printf 'external binary\n' > "${TEST_DIR}/target/bin/external-bin"
  mkdir -p "${TEST_DIR}/other"
  touch "${TEST_DIR}/other/external-profile.sh"
  ln -s "${TEST_DIR}/other/external-profile.sh" "${TEST_DIR}/target/profile.d/external--profile.sh"

  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]

  run grep -E 'external-bin' "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"
  [ "$status" -ne 0 ]

  run grep -E 'external--profile\.sh' "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"
  [ "$status" -ne 0 ]
}

@test "loader handles empty manifest.tsv cleanly without warnings or errors" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]

  manifest="${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"
  manifest_hash="${TEST_DIR}/home/.local/state/shimmer/manifest.hash"

  # Clear manifest to 0 bytes and update valid hash
  : > "$manifest"
  hash="$(cksum "$manifest")"
  printf '%s\n' "${hash%% *}" > "$manifest_hash"

  run sh -c '
    export SHIMMER_INTEGRITY_MODE=warn
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh"
  '
  [ "$status" -eq 0 ]
  [[ ! "$output" =~ "Integrity mismatch detected" ]]
  [[ ! "$output" =~ "CRITICAL INTEGRITY TAMPER" ]]
}

@test "loader ignores comment-only manifest lines and whitespace" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]

  manifest="${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"
  manifest_hash="${TEST_DIR}/home/.local/state/shimmer/manifest.hash"

  # Populate manifest with only comments and blank lines
  printf '# Comment 1\n\n# Comment 2\n   \n' > "$manifest"
  hash="$(cksum "$manifest")"
  printf '%s\n' "${hash%% *}" > "$manifest_hash"

  run sh -c '
    export SHIMMER_INTEGRITY_MODE=halt
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh"
  '
  [ "$status" -eq 0 ]
  [[ ! "$output" =~ "Integrity mismatch" ]]
  [[ ! "$output" =~ "CRITICAL INTEGRITY TAMPER" ]]
}


