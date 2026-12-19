#!/usr/bin/env bash

bats_require_minimum_version 1.5.0

# Resolve repository root dynamically
REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}" && while [ ! -f .mise.toml ] && [ "${PWD}" != "/" ]; do cd ..; done; pwd -P)"
export REPO_ROOT

common_setup() {
  TEST_DIR="$(mktemp -d)"
  TEST_DIR="$(realpath "${TEST_DIR}")"
  export TEST_DIR
  export HOME="${TEST_DIR}/home"
  mkdir -p "${HOME}"
  export XDG_STATE_HOME="${HOME}/.local/state"
  export XDG_CONFIG_HOME="${HOME}/.config"
  export XDG_DATA_HOME="${HOME}/.local/share"
  unset SHIMMER_MANIFEST_DIR SHIMMER_TARGET SHIMMER_CATEGORIES SHIMMER_SOURCE_DIR SHIMMER_MODE SHIMMER_MAX_CKSUM SHIMMER_MAX_HASH SHIMMER_INTEGRITY_MODE SHIMMER_DEBUG_MODE SHIMMER_CI SHIMMER_STAT_FLAG SHIMMER_STAT_FMT

  # Sandbox directory containing shimmer root package
  SANDBOX="${TEST_DIR}/sandbox"
  mkdir -p "${SANDBOX}/bin" "${SANDBOX}/profile.d"
  if [ -f "${REPO_ROOT}/bin/shimmer" ]; then
    cp "${REPO_ROOT}/bin/shimmer" "${SANDBOX}/bin/shimmer"
    chmod +x "${SANDBOX}/bin/shimmer"
  fi
  if [ -f "${REPO_ROOT}/profile.d/load-manifest.sh" ]; then
    cp "${REPO_ROOT}/profile.d/load-manifest.sh" "${SANDBOX}/profile.d/load-manifest.sh"
    chmod +x "${SANDBOX}/profile.d/load-manifest.sh"
  fi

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
  if [ -n "${TEST_DIR:-}" ] && [ -d "${TEST_DIR}" ]; then
    rm -rf "${TEST_DIR}"
  fi
}

manifest_to_legacy() {
  local manifest="$1" ck
  sed '1d;3d' "$manifest" > "${manifest}.legacy" || return
  mv "${manifest}.legacy" "$manifest" || return
  ck="$(cksum < "$manifest")" || return
  printf '%s\n' "${ck%% *}" > "${manifest%/*}/manifest.cksum"
}

manifest_verify_snapshot() {
  local header ck
  IFS=$'\t' read -r header ck < "$1" || return
  [ "$header" = '#shimmer-manifest-v1' ] || return
  [ "$ck" = "$(tail -n +2 "$1" | cksum | cut -d ' ' -f 1)" ]
}
