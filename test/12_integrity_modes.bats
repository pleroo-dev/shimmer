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

@test "warn mode sources modified script and reports mismatch post-load" {
  # Modify foo profile script to export a variable
  printf '\nexport SHIMMER_TEST_VAR=loaded_warn\n' >> "${SANDBOX}/foo/profile.d/some.lib"

  run sh -c '
    export SHIMMER_INTEGRITY_MODE=warn
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh"
    printf "ENV=%s\n" "$SHIMMER_TEST_VAR"
  '
  [ "$status" -eq 0 ]
  [[ "$output" =~ "ENV=loaded_warn" ]]
  [[ "$output" =~ "Integrity mismatch detected:" ]]
  [[ "$output" =~ "foo--some.lib" ]]
}

@test "halt mode aborts immediately on checksum mismatch without loading" {
  printf '\nexport SHIMMER_TEST_VAR=loaded_halt\n' >> "${SANDBOX}/foo/profile.d/some.lib"

  run sh -c '
    export SHIMMER_INTEGRITY_MODE=halt
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh" || exit 1
  '
  [ "$status" -ne 0 ]
  [[ "$output" =~ "Halting session" ]]
  [[ ! "$output" =~ "ENV=loaded_halt" ]]
}

@test "skip mode skips modified script but loads verified scripts" {
  # Add another verified script and link it
  mkdir -p "${SANDBOX}/foo/profile.d"
  printf 'export VERIFIED_VAR=ok\n' > "${SANDBOX}/foo/profile.d/verified.lib"
  ./shimmer/bin/shimmer

  # Modify only some.lib
  printf '\nexport SKIPPED_VAR=bad\n' >> "${SANDBOX}/foo/profile.d/some.lib"

  run sh -c '
    export SHIMMER_INTEGRITY_MODE=skip
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh"
    printf "VERIFIED=%s SKIPPED=%s\n" "$VERIFIED_VAR" "$SKIPPED_VAR"
  '
  [ "$status" -eq 0 ]
  [[ "$output" =~ "VERIFIED=ok" ]]
  [[ "$output" =~ "SKIPPED=" ]]
  [[ ! "$output" =~ "SKIPPED=bad" ]]
  [[ "$output" =~ "skipped loading:" ]]
}

@test "auto-update mode updates hash in manifest.tsv and loads script" {
  printf '\nexport AUTO_VAR=updated_ok\n' >> "${SANDBOX}/foo/profile.d/some.lib"

  # First run under auto-update (with SHIMMER_CI=1)
  run sh -c '
    export SHIMMER_CI=1
    export SHIMMER_INTEGRITY_MODE=auto-update
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh"
    printf "AUTO=%s\n" "$AUTO_VAR"
  '
  [ "$status" -eq 0 ]
  [[ "$output" =~ "AUTO=updated_ok" ]]
  [[ "$output" =~ "Integrity mismatch detected and updated:" ]]

  # Subsequent run under warn mode produces no mismatch
  run sh -c '
    export SHIMMER_INTEGRITY_MODE=warn
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh"
  '
  [ "$status" -eq 0 ]
  [[ ! "$output" =~ "Integrity mismatch detected" ]]
}

@test "tampering with manifest.tsv halts session startup immediately regardless of mode" {
  printf '\n# Tamper injection\n' >> "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"

  run sh -c '
    export SHIMMER_INTEGRITY_MODE=warn
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh" || exit 1
  '
  [ "$status" -ne 0 ]
  [[ "$output" =~ "CRITICAL INTEGRITY TAMPER" ]]
  [[ "$output" =~ "Halting session startup" ]]
}

@test "missing manifest.hash when manifest.tsv exists halts session startup immediately" {
  rm -f "${TEST_DIR}/home/.local/state/shimmer/manifest.hash"

  run sh -c '
    export SHIMMER_INTEGRITY_MODE=warn
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh" || exit 1
  '
  [ "$status" -ne 0 ]
  [[ "$output" =~ "CRITICAL INTEGRITY TAMPER" ]]
}


@test "metadata changes trigger integrity warnings when checksum is omitted" {
  ./shimmer/bin/shimmer --mode=snapshot --max-hash=0

  # Modify mtime of foo-thang to an earlier date
  touch -t 202611050000 "${SANDBOX}/foo/bin/foo-thang"

  run sh -c '
    export SHIMMER_INTEGRITY_MODE=warn
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh"
  '
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Integrity mismatch detected:" ]]
  [[ "$output" =~ "bin/foo-thang" ]]
}

@test "sourcing loader preserves shell word splitting when IFS was initially unset" {
  run sh -c '
    unset IFS
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh"
    args() { printf "%d\n" "$#"; }
    val="one two"
    args $val
  '
  [ "$status" -eq 0 ]
  [ "$output" = "2" ]
}

@test "loader does not redirect stdin during profile script execution" {
  printf 'read -r PROFILE_INPUT || true\nprintf "GOT=%%s\\n" "${PROFILE_INPUT}"\n' > "${SANDBOX}/foo/profile.d/prompt.sh"
  ./shimmer/bin/shimmer

  run sh -c '
    printf "terminal_keystroke\n" | . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh"
  '
  [ "$status" -eq 0 ]
  [[ "$output" =~ "GOT=terminal_keystroke" ]]
}

@test "touching a script with unchanged content does not trigger integrity mismatch" {
  # Modify mtime to a different date without altering content
  touch -t 202611050000 "${SANDBOX}/foo/profile.d/some.lib"

  run sh -c '
    export SHIMMER_INTEGRITY_MODE=halt
    . "'"${TARGET_DIR}"'/profile.d/shimmer--load-manifest.sh"
  '
  [ "$status" -eq 0 ]
  [[ ! "$output" =~ "Integrity mismatch" ]]
}



