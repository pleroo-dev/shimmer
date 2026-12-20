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

@test "manifest__compile publishes one verified target-bound snapshot" {
  link__apply "${SANDBOX}" "${TEST_DIR}/target" "bin profile.d"

  manifest_dir="${TEST_DIR}/home/.local/state/shimmer"
  run manifest__compile "${TEST_DIR}/target" "${SANDBOX}" "${TEST_DIR}/home/.local/state" 1048576
  [ "$status" -eq 0 ]

  [ -f "${manifest_dir}/manifest.tsv" ]
  [ ! -e "${manifest_dir}/manifest.cksum" ]
  manifest_verify_snapshot "${manifest_dir}/manifest.tsv"
  grep -Fxq "$(printf '#target\t%s' "${TEST_DIR}/target")" "${manifest_dir}/manifest.tsv"

  # Verify foo-thang and profile.d scripts are recorded
  expected_pfx="${TEST_DIR##*/}-sandbox"
  run grep "bin/foo-thang" "${manifest_dir}/manifest.tsv"
  [ "$status" -eq 0 ]
  run grep "profile.d/50--${expected_pfx}--foo--some.lib" "${manifest_dir}/manifest.tsv"
  [ "$status" -eq 0 ]
}

@test "manifest__compile sorts profile.d via sort -Vf and skips and warns on duplicate real_path targets" {
  link__apply "${SANDBOX}" "${TEST_DIR}/target" "profile.d"
  expected_pfx="${TEST_DIR##*/}-sandbox"

  # Add an earlier symlink (2--...) and a legacy unnumbered symlink (foo--some.lib) to the same target
  ln -s "../../sandbox/foo/profile.d/some.lib" "${TEST_DIR}/target/profile.d/2--early--foo--some.lib"
  ln -s "../../sandbox/foo/profile.d/some.lib" "${TEST_DIR}/target/profile.d/foo--some.lib"

  manifest_dir="${TEST_DIR}/home/.local/state/shimmer"
  run --separate-stderr manifest__compile "${TEST_DIR}/target" "${SANDBOX}" "${TEST_DIR}/home/.local/state" 1048576
  [ "$status" -eq 0 ]
  compile_stderr="${stderr}"

  # 2--early--foo--some.lib sorts before 50--... and foo--... under sort -Vf, so it wins
  run grep "profile.d/2--early--foo--some.lib" "${manifest_dir}/manifest.tsv"
  [ "$status" -eq 0 ]

  # Later duplicates pointing to foo/profile.d/some.lib are skipped
  run grep "profile.d/50--${expected_pfx}--foo--some.lib" "${manifest_dir}/manifest.tsv"
  [ "$status" -ne 0 ]
  run grep "profile.d/foo--some.lib" "${manifest_dir}/manifest.tsv"
  [ "$status" -ne 0 ]

  # Count total occurrences of foo/profile.d/some.lib in manifest.tsv -> exactly 1
  count="$(grep -Fc "${SANDBOX}/foo/profile.d/some.lib" "${manifest_dir}/manifest.tsv")"
  [ "$count" -eq 1 ]

  # Warning logged to stderr for skipped duplicates
  [[ "$compile_stderr" == *"Skipping duplicate profile.d target"* ]]
  [[ "$compile_stderr" == *"50--${expected_pfx}--foo--some.lib"* ]]
  [[ "$compile_stderr" == *"profile.d/foo--some.lib"* ]]
}

@test "manifest__verify_snapshot accepts valid v1 and rejects tampered or legacy manifests" {
  link__apply "${SANDBOX}" "${TEST_DIR}/target" "profile.d"
  manifest_dir="${TEST_DIR}/home/.local/state/shimmer"
  manifest__compile "${TEST_DIR}/target" "${SANDBOX}" "${TEST_DIR}/home/.local/state" 1048576

  snapshot="${TEST_DIR}/snapshot.tsv"
  run manifest__verify_snapshot "${manifest_dir}/manifest.tsv" "${snapshot}"
  [ "$status" -eq 0 ]
  [ -f "${snapshot}" ]

  # Tampered payload is rejected
  cp "${manifest_dir}/manifest.tsv" "${TEST_DIR}/tampered.tsv"
  printf 'P\t/malicious\t0:0:0\tprofile.d/bad\n' >> "${TEST_DIR}/tampered.tsv"
  run manifest__verify_snapshot "${TEST_DIR}/tampered.tsv" "${snapshot}"
  [ "$status" -ne 0 ]

  # Legacy sidecar manifest is rejected
  cp "${manifest_dir}/manifest.tsv" "${TEST_DIR}/legacy.tsv"
  manifest_to_legacy "${TEST_DIR}/legacy.tsv"
  run manifest__verify_snapshot "${TEST_DIR}/legacy.tsv" "${snapshot}"
  [ "$status" -ne 0 ]
}

@test "manifest__compute_sig detects GNU stat even when uname reports Darwin" {
  mock_bin="${TEST_DIR}/mock_darwin"
  mkdir -p "${mock_bin}"
  cat <<'EOF' > "${mock_bin}/uname"
#!/bin/sh
printf 'Darwin\n'
EOF
  chmod +x "${mock_bin}/uname"

  # Mock GNU stat (-c '%Y:%s' succeeds; -f dumps multi-line filesystem stats)
  cat <<'EOF' > "${mock_bin}/stat"
#!/bin/sh
if [ "$1" = "-c" ] && [ "$2" = "%Y:%s" ]; then
  wc_bytes="$(wc -c < "$3" | tr -d ' ')"
  printf '1700000123:%s\n' "${wc_bytes}"
  exit 0
fi
if [ "$1" = "-f" ]; then
  printf '  File: "%s"\n    ID: deadbeef Namelen: 255 Type: apfs\nBlock size: 4096\n' "$3"
  exit 1
fi
exit 1
EOF
  chmod +x "${mock_bin}/stat"

  test_file="${TEST_DIR}/darwin_gnu.sh"
  printf 'export FOO=1\n' > "${test_file}"

  PATH="${mock_bin}:${PATH}"
  MANIFEST__STAT_FLAG=""
  MANIFEST__STAT_FMT=""
  _manifest__stat_meta "${test_file}"
  [ "$MANIFEST__STAT_FLAG" = "-c" ]
  [ "$MANIFEST__STAT_FMT" = "%Y:%s" ]

  run manifest__compute_sig "${test_file}" 1048576
  [ "$status" -eq 0 ]
  [[ "$output" =~ ^1700000123:13:[0-9]+$ ]]
}

@test "manifest__compute_sig falls back to BSD stat -f when -c is unsupported" {
  mock_bin="${TEST_DIR}/mock_bsd"
  mkdir -p "${mock_bin}"
  cat <<'EOF' > "${mock_bin}/stat"
#!/bin/sh
if [ "$1" = "-c" ]; then
  printf 'stat: illegal option -- c\n' >&2
  exit 1
fi
if [ "$1" = "-f" ] && [ "$2" = "%m:%z" ]; then
  wc_bytes="$(wc -c < "$3" | tr -d ' ')"
  printf '1700000456:%s\n' "${wc_bytes}"
  exit 0
fi
exit 1
EOF
  chmod +x "${mock_bin}/stat"

  test_file="${TEST_DIR}/bsd_only.sh"
  printf 'export BAR=2\n' > "${test_file}"

  PATH="${mock_bin}:${PATH}"
  MANIFEST__STAT_FLAG=""
  MANIFEST__STAT_FMT=""
  _manifest__stat_meta "${test_file}"
  [ "$MANIFEST__STAT_FLAG" = "-f" ]
  [ "$MANIFEST__STAT_FMT" = "%m:%z" ]

  run manifest__compute_sig "${test_file}" 1048576
  [ "$status" -eq 0 ]
  [[ "$output" =~ ^1700000456:13:[0-9]+$ ]]
}

@test "manifest__compute_sig self-heals stale SHIMMER_STAT_FLAG mismatching active stat" {
  test_file="${TEST_DIR}/self_heal.sh"
  printf 'export BAZ=3\n' > "${test_file}"

  # Simulate stale BSD flags (-f %m:%z) against GNU stat
  MANIFEST__STAT_FLAG="-f"
  MANIFEST__STAT_FMT="%m:%z"

  _manifest__stat_meta "${test_file}"
  [ "$MANIFEST__STAT_FLAG" = "-c" ]
  [ "$MANIFEST__STAT_FMT" = "%Y:%s" ]

  run manifest__compute_sig "${test_file}" 1048576
  [ "$status" -eq 0 ]
  [[ "$output" =~ ^[0-9]+:13:[0-9]+$ ]]
}

@test "manifest__compute_sig degrades cleanly to single-line empty metadata when stat fails" {
  mock_bin="${TEST_DIR}/mock_broken"
  mkdir -p "${mock_bin}"
  cat <<'EOF' > "${mock_bin}/stat"
#!/bin/sh
printf '  File: "%s"\n    ID: broken multi-line output\n' "$3"
exit 1
EOF
  chmod +x "${mock_bin}/stat"

  test_file="${TEST_DIR}/broken_stat.sh"
  printf 'export QUX=4\n' > "${test_file}"

  PATH="${mock_bin}:${PATH}"
  MANIFEST__STAT_FLAG=""
  MANIFEST__STAT_FMT=""

  run manifest__compute_sig "${test_file}" 1048576
  [ "$status" -eq 0 ]
  [ "$output" = "::" ]
}
