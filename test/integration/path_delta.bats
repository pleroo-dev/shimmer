#!/usr/bin/env bats

load ../test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "path-delta produces no output when PATH is unchanged" {
  export SHIMMER_PRE_PATH="/bin:/usr/bin"
  export PATH="/bin:/usr/bin"

  run "${REPO_ROOT}/lib/debug/path-delta.sh"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "path-delta reports added and removed directories" {
  export SHIMMER_PRE_PATH="/bin:/usr/bin:/opt/old"
  export PATH="/bin:/usr/bin:/opt/new"

  run "${REPO_ROOT}/lib/debug/path-delta.sh"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "~PATH: +/opt/new" ]]
  [[ "$output" =~ "~PATH: -/opt/old" ]]
}

@test "path-delta reports reordered directories with post-state pairs" {
  export SHIMMER_PRE_PATH="/bin:/usr/bin"
  export PATH="/usr/bin:/bin"

  run "${REPO_ROOT}/lib/debug/path-delta.sh"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "~PATH: /usr/bin <-> /bin" ]]
}

@test "path-delta integrates with profile-load SHIMMER_PROFILE_POST_COMMAND" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  printf 'PATH="%s/extra:${PATH}"\nexport PATH\n' "${TEST_DIR}" > "${SANDBOX}/foo/profile.d/some.lib"
  ./bin/shimmer apply

  run "${SHIMMER_TEST_SHELL:-sh}" -c '
    export SHIMMER_MANIFEST_DIR="$1"
    export SHIMMER_PROFILE_POST_COMMAND="$2"
    eval "$("$3" profile-load "*foo--some.lib")"
  ' _ "${XDG_STATE_HOME}/shimmer" "${REPO_ROOT}/lib/debug/path-delta.sh" "${SANDBOX}/bin/shimmer"
  [ "$status" -eq 0 ]
  [[ "$output" == *"~PATH: +${TEST_DIR}/extra"* ]]
}
