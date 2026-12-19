#!/usr/bin/env bats

load ../test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "eval stream mode outputs sourcing statements for verified profile scripts" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  run "${SANDBOX}/profile.d/load-manifest.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *". '${SANDBOX}/foo/profile.d/some.lib'"* ]]
}

@test "eval stream preserves literal profile names and hook context" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  name="both'\" quotes.sh"
  printf 'printf "loaded\\n"\nreturn 7\n' > "${SANDBOX}/foo/profile.d/${name}"
  ./bin/shimmer apply

  export SHIMMER_PROFILE_PRE_COMMAND='printf "pre:%s:%s:%s\n" "$SHIMMER_HOOK_SCRIPT" "$SHIMMER_HOOK_TARGET" "$SHIMMER_PRE_PATH"'
  export SHIMMER_PROFILE_POST_COMMAND='printf "post:%s:%s:%s\n" "$SHIMMER_HOOK_SCRIPT" "$SHIMMER_HOOK_TARGET" "$SHIMMER_HOOK_STATUS"'
  shell="${SHIMMER_TEST_SHELL:-sh}"
  run "$shell" -c '. "$1"' sh "${SANDBOX}/profile.d/load-manifest.sh"
  [ "$status" -eq 0 ]
  direct="$output"
  [[ "$direct" == *"loaded"* ]]
  [[ "$direct" == *"${SANDBOX}/foo/profile.d/${name}:7"* ]]

  "$shell" "${SANDBOX}/profile.d/load-manifest.sh" > "${TEST_DIR}/stream"
  run "$shell" "${TEST_DIR}/stream"
  [ "$status" -eq 0 ]
  [ "$output" = "$direct" ]
}

@test "eval stream mode aborts with error on halt integrity mode mismatch" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  # Tamper with foo/profile.d/some.lib
  echo "echo tampered" > "${SANDBOX}/foo/profile.d/some.lib"

  export SHIMMER_INTEGRITY_MODE="halt"
  run --separate-stderr "${SANDBOX}/profile.d/load-manifest.sh"
  [ "$status" -ne 0 ]
  [[ "$stderr" =~ "Integrity mismatch" ]]
  [[ "$output" =~ "return 1" ]]
}

@test "load-manifest executes pre and post hooks with context variables" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  hook_log="${TEST_DIR}/hook.log"
  export SHIMMER_PROFILE_PRE_COMMAND="printf 'PRE:%s:%s\n' \"\${SHIMMER_HOOK_SCRIPT}\" \"\${SHIMMER_HOOK_TARGET}\" >> '${hook_log}'"
  export SHIMMER_PROFILE_POST_COMMAND="printf 'POST:%s:%s\n' \"\${SHIMMER_HOOK_SCRIPT}\" \"\${SHIMMER_HOOK_STATUS}\" >> '${hook_log}'"

  # Source directly
  run bash -c "export SHIMMER_PROFILE_PRE_COMMAND='${SHIMMER_PROFILE_PRE_COMMAND}'; export SHIMMER_PROFILE_POST_COMMAND='${SHIMMER_PROFILE_POST_COMMAND}'; source '${SANDBOX}/profile.d/load-manifest.sh'"
  [ "$status" -eq 0 ]

  expected_pfx="${TEST_DIR##*/}-sandbox"
  [ -f "${hook_log}" ]
  grep -Fq "PRE:50--${expected_pfx}--foo--some.lib:" "${hook_log}"
  grep -Fq "POST:50--${expected_pfx}--foo--some.lib:0" "${hook_log}"
}

@test "load-manifest unsets internal functions and scratch variables after run" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  run bash -c "source '${SANDBOX}/profile.d/load-manifest.sh'; test -z \"\${_shimmer_manifest_file}\" && type _shimmer_now 2>&1"
  [ "$status" -ne 0 ] # type _shimmer_now fails because it was unset
}
