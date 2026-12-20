#!/usr/bin/env bats

load ../test_helper

setup() {
  common_setup
  ENTRYPOINT="${REPO_ROOT}/sandbox/entrypoint.sh"
  ASSETS="${TEST_DIR}/assets"
  MOUNT="${TEST_DIR}/mount"
  SBX_ROOT="${TEST_DIR}/sbx"
  MANIFEST="${TEST_DIR}/manifest.txt"
  mkdir -p "${ASSETS}/scenarios/sample" "${MOUNT}" "${SBX_ROOT}"
  cp "${REPO_ROOT}/sandbox/resolve-shell.sh" "${ASSETS}/resolve-shell.sh"
  chmod +x "${ASSETS}/resolve-shell.sh"
  printf '%s\n' "$(command -v sh)" > "${ASSETS}/default-shell"
  cat > "${MANIFEST}" <<EOF
/opt/bash_5.3.20/bin/bash
/opt/dash_0.5.12/bin/dash
/opt/ksh_1.0.10/bin/ksh
/opt/zsh_5.9.2/bin/zsh
EOF
  export SHIMMER_SANDBOX_ROOT="${SBX_ROOT}"
  export SHIMMER_SANDBOX_MOUNT="${MOUNT}"
  export SHIMMER_SANDBOX_ASSETS="${ASSETS}"
  export SHIMMER_BIN_DIR="${REPO_ROOT}/bin"
  export SHIMMER_SHELL_MANIFEST="${MANIFEST}"
}

teardown() {
  chmod -R u+w "${MOUNT}" "${SBX_ROOT}" 2>/dev/null || true
  common_teardown
}

@test "entrypoint stages semantic directories into HOME=/sandbox and preserves symlinks" {
  mkdir -p "${MOUNT}/sources/s1/pkg/bin" "${MOUNT}/external/ext" "${MOUNT}/target/bin" "${MOUNT}/config" "${MOUNT}/state"
  printf '#!/bin/sh\necho external\n' > "${MOUNT}/target/bin/keep"
  chmod +x "${MOUNT}/target/bin/keep"
  printf '#!/bin/sh\necho pkg\n' > "${MOUNT}/sources/s1/pkg/bin/tool"
  chmod +x "${MOUNT}/sources/s1/pkg/bin/tool"
  ln -s "missing-target" "${MOUNT}/external/ext/dangling"
  printf '[sources]\npath=%s/sources/s1\n' "${SBX_ROOT}" > "${MOUNT}/config/sources.list"
  printf 'marker\n' > "${MOUNT}/state/marker.txt"

  run "${ENTRYPOINT}" -- sh -c '
    printf "HOME=%s\nXDG_CFG=%s\nXDG_STATE=%s\n" "$HOME" "$XDG_CONFIG_HOME" "$XDG_STATE_HOME"
    test -L "$HOME/external/ext/dangling"
    test -f "$HOME/.config/shimmer/sources.list"
    test -f "$HOME/.local/state/shimmer/marker.txt"
    test -x "$HOME/.local/bin/keep"
    test -x "$HOME/sources/s1/pkg/bin/tool"
  '
  [ "$status" -eq 0 ]
  [[ "$output" == *"HOME=${SBX_ROOT}"* ]]
  [[ "$output" == *"XDG_CFG=${SBX_ROOT}/.config"* ]]
  [[ "$output" == *"XDG_STATE=${SBX_ROOT}/.local/state"* ]]
}

@test "entrypoint leaves read-only host mount untouched while shimmer mutates sandbox" {
  mkdir -p "${MOUNT}/sources/s1/pkg/bin" "${MOUNT}/config"
  printf '#!/bin/sh\necho hi\n' > "${MOUNT}/sources/s1/pkg/bin/hello"
  chmod +x "${MOUNT}/sources/s1/pkg/bin/hello"
  printf '[sources]\npath=%s/sources/s1\n' "${SBX_ROOT}" > "${MOUNT}/config/sources.list"
  chmod -R a-w "${MOUNT}"

  run "${ENTRYPOINT}" -- sh -c 'shimmer apply && test -L "$HOME/.local/bin/hello" && test -f "$XDG_STATE_HOME/shimmer/manifest.tsv"'
  [ "$status" -eq 0 ]
  [ ! -e "${MOUNT}/state" ]
}

@test "entrypoint executes env, setup.sh, run.sh, and verify.sh in order" {
  sdir="${ASSETS}/scenarios/sample"
  printf 'DEMO_FLAG=from-env\n' > "${sdir}/env"
  printf 'printf "setup:%%s\\n" "$DEMO_FLAG" >> "$HOME/order.log"\n' > "${sdir}/setup.sh"
  printf 'printf "run:%%s\\n" "$DEMO_FLAG" >> "$HOME/order.log"\n' > "${sdir}/run.sh"
  printf 'cat "$HOME/order.log"\ngrep -qx "setup:from-env" "$HOME/order.log" && grep -qx "run:from-env" "$HOME/order.log"\n' > "${sdir}/verify.sh"

  run "${ENTRYPOINT}" --verify sample
  [ "$status" -eq 0 ]
  [[ "$output" == *"setup:from-env"* ]]
  [[ "$output" == *"run:from-env"* ]]

  # Propagate verify.sh failure status
  printf 'exit 42\n' > "${sdir}/verify.sh"
  run "${ENTRYPOINT}" --verify sample
  [ "$status" -eq 42 ]
}

@test "entrypoint --list prints built-in scenarios and shells" {
  run "${ENTRYPOINT}" --list
  [ "$status" -eq 0 ]
  [[ "$output" == *"Built-in scenarios:"* ]]
  [[ "$output" == *"sample"* ]]
  [[ "$output" == *"Available shells:"* ]]
  [[ "$output" == *"zsh:"* ]]
}

@test "entrypoint exits non-zero for unknown scenario or missing verify.sh" {
  run --separate-stderr "${ENTRYPOINT}" does-not-exist
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"unknown scenario: does-not-exist"* ]]

  run --separate-stderr "${ENTRYPOINT}" --verify sample
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"verify.sh"* ]]
}
