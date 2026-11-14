#!/usr/bin/env bash

common_setup() {
  TEST_DIR="$(mktemp -d)"
  TEST_DIR="$(realpath "${TEST_DIR}")"
  export HOME="${TEST_DIR}/home"
  mkdir -p "${HOME}"
  export XDG_STATE_HOME="${HOME}/.local/state"
  export XDG_CONFIG_HOME="${HOME}/.config"
  export XDG_DATA_HOME="${HOME}/.local/share"
  unset SHIMMER_MANIFEST_DIR SHIMMER_TARGET SHIMMER_CATEGORIES SHIMMER_SOURCE_DIR SHIMMER_MODE

  # Sandbox directory containing shimmer package
  SANDBOX="${TEST_DIR}/sandbox"
  mkdir -p "${SANDBOX}/shimmer"
  cp -r "${BATS_TEST_DIRNAME}/../shimmer/"* "${SANDBOX}/shimmer/"
  chmod +x "${SANDBOX}/shimmer/bin/shimmer"

  # Create packages
  mkdir -p "${SANDBOX}/foo/bin" "${SANDBOX}/foo/profile.d"
  touch "${SANDBOX}/foo/bin/foo-thang"
  touch "${SANDBOX}/foo/profile.d/some.lib"

  mkdir -p "${SANDBOX}/bar/bin" "${SANDBOX}/bar/profile.d"
  touch "${SANDBOX}/bar/bin/bar-thang"
  touch "${SANDBOX}/bar/profile.d/some.lib"

  mkdir -p "${SANDBOX}/zee/bin" "${SANDBOX}/zee/profile.d"
  touch "${SANDBOX}/zee/bin/bar-thang"
  touch "${SANDBOX}/zee/bin/zee-thang"
  touch "${SANDBOX}/zee/profile.d/some.lib"

  # Special directories to ignore
  mkdir -p "${SANDBOX}/_ignore_dir/bin"
  touch "${SANDBOX}/_ignore_dir/bin/ignored-tool"
  mkdir -p "${SANDBOX}/.hidden_pkg/bin"
  touch "${SANDBOX}/.hidden_pkg/bin/hidden-tool"
}

common_teardown() {
  rm -rf "${TEST_DIR}"
}
