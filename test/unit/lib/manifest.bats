#!/usr/bin/env bats

load ../../test_helper

setup() {
  common_setup
  source "${REPO_ROOT}/lib/log.sh"
  source "${REPO_ROOT}/lib/link.sh"
  source "${REPO_ROOT}/lib/manifest.sh"
}

teardown() {
  common_teardown
}

@test "manifest__compute_sig includes checksum when size is below max-cksum" {
  test_file="${TEST_DIR}/sample.sh"
  echo 'echo "hello"' > "${test_file}"

  run manifest__compute_sig "${test_file}" 1048576
  [ "$status" -eq 0 ]
  # Format should be mtime:size:checksum
  [[ "$output" =~ ^[0-9]+:[0-9]+:[0-9]+$ ]]
}

@test "manifest__compute_sig omits checksum when size exceeds max-cksum" {
  test_file="${TEST_DIR}/large.bin"
  # Write 100 bytes
  printf "%100s" " " > "${test_file}"

  run manifest__compute_sig "${test_file}" 50
  [ "$status" -eq 0 ]
  # Format should end with trailing colon (omitted checksum)
  [[ "$output" =~ ^[0-9]+:100:$ ]]
}

@test "manifest__compile generates manifest.tsv and valid sidecar manifest.cksum" {
  link__apply "${SANDBOX}" "${TEST_DIR}/target" "bin profile.d"

  manifest_dir="${TEST_DIR}/home/.local/state/shimmer"
  run manifest__compile "${TEST_DIR}/target" "${SANDBOX}" "${TEST_DIR}/home/.local/state" 1048576
  [ "$status" -eq 0 ]

  [ -f "${manifest_dir}/manifest.tsv" ]
  [ -f "${manifest_dir}/manifest.cksum" ]

  # Check that manifest.cksum matches cksum of manifest.tsv
  actual_ck="$(cksum "${manifest_dir}/manifest.tsv")"
  actual_ck="${actual_ck%% *}"
  recorded_ck="$(cat "${manifest_dir}/manifest.cksum")"
  [ "$actual_ck" = "$recorded_ck" ]

  # Verify load-manifest.sh is excluded
  run grep "load-manifest.sh" "${manifest_dir}/manifest.tsv"
  [ "$status" -ne 0 ]

  # Verify foo-thang and profile.d scripts are recorded
  run grep "bin/foo-thang" "${manifest_dir}/manifest.tsv"
  [ "$status" -eq 0 ]
  run grep "profile.d/foo--some.lib" "${manifest_dir}/manifest.tsv"
  [ "$status" -eq 0 ]
}
