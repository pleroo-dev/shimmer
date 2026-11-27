#!/usr/bin/env bats

load ../test_helper

setup() {
  common_setup
  cd "${SANDBOX}"
}

teardown() {
  common_teardown
}

@test "describe-runner executes successfully and prints profile header" {
  run "${REPO_ROOT}/scripts/describe-runner.sh"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "RUNNER ENVIRONMENT PROFILE" ]]
  [[ "$output" =~ "[RUNNER CONTEXT]" ]]
  [[ "$output" =~ "[CONTAINER RUNTIME]" ]]
  [[ "$output" =~ "[TOOLCHAIN SPECS]" ]]
}

@test "describe-runner detects GitHub Actions context when GITHUB_ACTIONS is set" {
  export GITHUB_ACTIONS="true"
  export RUNNER_NAME="test-gha-runner-42"
  run "${REPO_ROOT}/scripts/describe-runner.sh"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "GitHub Actions (test-gha-runner-42)" ]]
}

@test "describe-runner detects architecture emulation when host differs from container" {
  export SHIMMER_HOST_ARCH="x86_64"
  # Force container arch to differ in subshell check if host is arm64, or vice versa
  current="$(uname -m)"
  if [ "$current" = "x86_64" ]; then
    export SHIMMER_HOST_ARCH="arm64"
  else
    export SHIMMER_HOST_ARCH="x86_64"
  fi
  run "${REPO_ROOT}/scripts/describe-runner.sh"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Emulation Active:   YES (Emulated:" ]]
}

@test "describe-runner detects native execution when host matches container" {
  export SHIMMER_HOST_ARCH="$(uname -m)"
  run "${REPO_ROOT}/scripts/describe-runner.sh"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Emulation Active:   No (Native execution:" ]]
}

@test "describe-runner prints tested shell versions when manifest is present" {
  manifest_mock="${SANDBOX}/mock_manifest.txt"
  cat <<'EOF' > "${manifest_mock}"
/opt/bash_3.2.57/bin/bash
/opt/bash_5.2.15/bin/bash
/opt/dash_0.5.11/bin/dash
/opt/ksh_93u+20120801/bin/ksh
/opt/yash_2.53/bin/yash
EOF
  export SHIMMER_MANIFEST_FILE="${manifest_mock}"
  run "${REPO_ROOT}/scripts/describe-runner.sh"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "[TESTED SHELL VERSIONS]" ]]
  [[ "$output" =~ "bash      : 3.2.57, 5.2.15" ]]
  [[ "$output" =~ "dash      : 0.5.11" ]]
  [[ "$output" =~ "ksh       : 93u+20120801" ]]
  [[ "$output" =~ "yash      : 2.53" ]]
}
