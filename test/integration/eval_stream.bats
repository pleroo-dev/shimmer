#!/usr/bin/env bats

load ../test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "profile-load outputs pure sourcing statements for verified profile scripts" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  run "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer profile-load
  [ "$status" -eq 0 ]
  [[ "$output" == *". '${SANDBOX}/foo/profile.d/some.lib'"* ]]
  [[ "$output" != *"_shimmer_"* ]]
}

@test "profile-load preserves literal profile names and hook context" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  name="both'\" quotes.sh"
  printf 'printf "loaded\\n"\nreturn 7\n' > "${SANDBOX}/foo/profile.d/${name}"
  ./bin/shimmer apply

  export SHIMMER_PROFILE_PRE_COMMAND='printf "pre:%s:%s:%s\n" "$SHIMMER_HOOK_SCRIPT" "$SHIMMER_HOOK_TARGET" "$SHIMMER_PRE_PATH"'
  export SHIMMER_PROFILE_POST_COMMAND='printf "post:%s:%s:%s\n" "$SHIMMER_HOOK_SCRIPT" "$SHIMMER_HOOK_TARGET" "$SHIMMER_HOOK_STATUS"'
  shell="${SHIMMER_TEST_SHELL:-sh}"
  "$shell" ./bin/shimmer profile-load > "${TEST_DIR}/stream"
  run "$shell" "${TEST_DIR}/stream"
  [ "$status" -eq 0 ]
  [[ "$output" == *"loaded"* ]]
  [[ "$output" == *"${SANDBOX}/foo/profile.d/${name}:7"* ]]
}

@test "profile-load aborts with error on halt integrity mode mismatch" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply
  echo "echo tampered" > "${SANDBOX}/foo/profile.d/some.lib"

  export SHIMMER_INTEGRITY_MODE="halt"
  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer profile-load
  [ "$status" -ne 0 ]
  [[ "$stderr" =~ "Integrity mismatch" ]]
  [ "$output" = "return 1 2>/dev/null || exit 1" ]
}

@test "profile-load executes pre and post hooks with context variables and cleans scratch vars" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  hook_log="${TEST_DIR}/hook.log"
  export SHIMMER_PROFILE_PRE_COMMAND="printf 'PRE:%s:%s\n' \"\${SHIMMER_HOOK_SCRIPT}\" \"\${SHIMMER_HOOK_TARGET}\" >> '${hook_log}'"
  export SHIMMER_PROFILE_POST_COMMAND="printf 'POST:%s:%s\n' \"\${SHIMMER_HOOK_SCRIPT}\" \"\${SHIMMER_HOOK_STATUS}\" >> '${hook_log}'"

  run bash -c '. <("$1" profile-load); test -z "${_shimmer_pre_hook_path:-}" && test -z "${_shimmer_status:-}"' _ "${SANDBOX}/bin/shimmer"
  [ "$status" -eq 0 ]

  expected_pfx="${TEST_DIR##*/}-sandbox"
  [ -f "${hook_log}" ]
  grep -Fq "PRE:50--${expected_pfx}--foo--some.lib:" "${hook_log}"
  grep -Fq "POST:50--${expected_pfx}--foo--some.lib:0" "${hook_log}"
}

@test "profile-load leaves no _shimmer_* state in calling shell" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  run bash -c '. <("$1" profile-load); test -z "$(set | grep "^_shimmer_" || true)"' _ "${SANDBOX}/bin/shimmer"
  [ "$status" -eq 0 ]
}
