#!/usr/bin/env bats

load ../../test_helper

setup() {
  common_setup
  RESOLVER="${REPO_ROOT}/sandbox/resolve-shell.sh"
  MANIFEST="${TEST_DIR}/manifest.txt"
  cat >"${MANIFEST}" <<'EOF'
/opt/bash_3.2.57/bin/bash
/opt/bash_5.2.37/bin/bash
/opt/bash_5.3.20/bin/bash
/opt/dash_0.5.11.5/bin/dash
/opt/dash_0.5.12/bin/dash
/opt/ksh_1.0.10/bin/ksh
/opt/zsh_5.8.1/bin/zsh
/opt/ksh_1.0.8/bin/ksh
/opt/zsh_5.9.2/bin/zsh
EOF
}

teardown() {
  common_teardown
}

@test "resolve-shell resolves latest version for bash, dash, ksh, and zsh" {
  run "${RESOLVER}" --manifest "${MANIFEST}" bash
  [ "$status" -eq 0 ]
  [ "$output" = "/opt/bash_5.3.20/bin/bash" ]

  run "${RESOLVER}" --manifest "${MANIFEST}" dash latest
  [ "$status" -eq 0 ]
  [ "$output" = "/opt/dash_0.5.12/bin/dash" ]

  run "${RESOLVER}" --manifest "${MANIFEST}" ksh
  [ "$status" -eq 0 ]
  [ "$output" = "/opt/ksh_1.0.10/bin/ksh" ]

  run "${RESOLVER}" --manifest "${MANIFEST}" zsh
  [ "$status" -eq 0 ]
  [ "$output" = "/opt/zsh_5.9.2/bin/zsh" ]
}

@test "resolve-shell matches pinned version prefixes literally" {
  run "${RESOLVER}" --manifest "${MANIFEST}" bash 3.2
  [ "$status" -eq 0 ]
  [ "$output" = "/opt/bash_3.2.57/bin/bash" ]

  run "${RESOLVER}" --manifest "${MANIFEST}" dash 0.5.11
  [ "$status" -eq 0 ]
  [ "$output" = "/opt/dash_0.5.11.5/bin/dash" ]

  run "${RESOLVER}" --manifest "${MANIFEST}" ksh 1.0.8
  [ "$status" -eq 0 ]
  [ "$output" = "/opt/ksh_1.0.8/bin/ksh" ]

  run "${RESOLVER}" --manifest "${MANIFEST}" zsh 5.9
  [ "$status" -eq 0 ]
  [ "$output" = "/opt/zsh_5.9.2/bin/zsh" ]
}

@test "resolve-shell --list displays families and versions" {
  run "${RESOLVER}" --manifest "${MANIFEST}" --list
  [ "$status" -eq 0 ]
  [[ "$output" == *"bash: 3.2.57 5.2.37 5.3.20"* ]]
  [[ "$output" == *"dash: 0.5.11.5 0.5.12"* ]]
  [[ "$output" == *"ksh: 1.0.8 1.0.10"* ]]
  [[ "$output" == *"zsh: 5.8.1 5.9.2"* ]]
}

@test "resolve-shell exits non-zero with helpful stderr on unknown family or version" {
  run --separate-stderr "${RESOLVER}" --manifest "${MANIFEST}" nosuchshell
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"Available families:"* ]]
  [[ "$stderr" == *"bash:"* ]]

  run --separate-stderr "${RESOLVER}" --manifest "${MANIFEST}" bash 9.9
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"Available bash entries:"* ]]
  [[ "$stderr" == *"/opt/bash_5.3.20/bin/bash"* ]]
}
