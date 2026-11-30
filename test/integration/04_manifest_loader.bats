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

@test "manifest loader teardown does not unset caller environment variables" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply
  ./bin/shimmer cksum

  run bash -c "
    _type='caller_type'
    _target='caller_target'
    _rel='caller_rel'
    _dur='caller_dur'
    _arg='caller_arg'
    _bname='caller_bname'
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    source '${SANDBOX}/profile.d/load-manifest.sh'
    echo \"TYPE=\${_type};TARGET=\${_target};REL=\${_rel};DUR=\${_dur};ARG=\${_arg};BNAME=\${_bname}\"
  "
  [ "$status" -eq 0 ]
  [ "$output" = "TYPE=caller_type;TARGET=caller_target;REL=caller_rel;DUR=caller_dur;ARG=caller_arg;BNAME=caller_bname" ]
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
  expected_pfx="${TEST_DIR##*/}-sandbox"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"Integrity mismatch on profile.d/50--${expected_pfx}--foo--some.lib"* ]]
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

@test "sourcing load-manifest in POSIX sh directly loads profile scripts" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  echo 'export POSIX_SH_LOADED="yes"' >> "${SANDBOX}/foo/profile.d/some.lib"
  ./bin/shimmer cksum

  run sh -c "
    unset BASH_VERSION
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    . '${SANDBOX}/profile.d/load-manifest.sh'
    echo \"POSIX=\$POSIX_SH_LOADED\"
  "
  [ "$status" -eq 0 ]
  [[ "$output" =~ "POSIX=yes" ]]
}

@test "auto-update degrades to warn when manifest.cksum is not writable" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  # Modify source file
  echo 'echo "tampered"' >> "${SANDBOX}/foo/profile.d/some.lib"

  manifest_cksum="${TEST_DIR}/home/.local/state/shimmer/manifest.cksum"
  orig_ck="$(cat "${manifest_cksum}")"
  chmod 444 "${manifest_cksum}"

  run --separate-stderr bash -c "
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    export SHIMMER_INTEGRITY_MODE=auto-update
    export SHIMMER_CI=1
    source '${SANDBOX}/profile.d/load-manifest.sh'
  "
  chmod 644 "${manifest_cksum}"
  [ "$status" -eq 0 ]
  [[ "$stderr" =~ "Integrity mismatch detected" ]]
  [[ ! "$stderr" =~ "updated" ]]
  [ "$(cat "${manifest_cksum}")" = "${orig_ck}" ]
}

@test "sequence ordering in sources.list governs startup load order and skips duplicates" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  src_late="${TEST_DIR}/src_late"
  src_early="${TEST_DIR}/src_early"
  mkdir -p "${src_late}/alpha/profile.d" "${src_early}/zeta/profile.d"
  printf 'ORDER="${ORDER:-} late"; export ORDER\n' > "${src_late}/alpha/profile.d/run.sh"
  printf 'ORDER="${ORDER:-} early"; export ORDER\n' > "${src_early}/zeta/profile.d/run.sh"

  ./bin/shimmer dir add "${src_late}" sequence=80 prefix=late
  ./bin/shimmer dir add "${src_early}" sequence=10 prefix=early

  # Even though alpha < zeta alphabetically, sequence 10 must load before sequence 80
  [ -L "${TARGET_DIR}/profile.d/10--early--zeta--run.sh" ]
  [ -L "${TARGET_DIR}/profile.d/80--late--alpha--run.sh" ]

  # Create a manual duplicate symlink in profile.d pointing to early script and re-cksum
  ln -s "../../src_early/zeta/profile.d/run.sh" "${TARGET_DIR}/profile.d/95--dup--zeta--run.sh"
  run --separate-stderr ./bin/shimmer cksum
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"Skipping duplicate profile.d target"* ]]

  run sh -c "
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    . '${SANDBOX}/profile.d/load-manifest.sh'
    printf 'RESULT=%s\n' \"\${ORDER}\"
  "
  [ "$status" -eq 0 ]
  [ "$output" = "RESULT= early late" ]
}
