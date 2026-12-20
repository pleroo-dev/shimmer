#!/usr/bin/env bats

load ../../test_helper

setup() {
  common_setup
  source "${REPO_ROOT}/lib/log.sh"
  source "${REPO_ROOT}/lib/link.sh"
  source "${REPO_ROOT}/lib/manifest.sh"
  source "${REPO_ROOT}/lib/profile_load.sh"
  source "${REPO_ROOT}/lib/source.sh"
}

teardown() {
  common_teardown
}

@test "profile_load__run returns 0 silently when manifest.tsv is missing" {
  run --separate-stderr profile_load__run "${TEST_DIR}/empty-state" ""
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -z "$stderr" ]
}

@test "profile_load__run emits pure single-quoted source lines without caller leakage" {
  printf 'export PL_LOADED="yes"\n' > "${SANDBOX}/foo/profile.d/some.lib"
  link__apply "${SANDBOX}" "${TEST_DIR}/target" "profile.d"
  manifest_dir="${XDG_STATE_HOME}/shimmer"
  manifest__compile "${TEST_DIR}/target" "${SANDBOX}" "${XDG_STATE_HOME}" 1048576

  run --separate-stderr profile_load__run "${XDG_STATE_HOME}" ""
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [[ "$output" == *". '${SANDBOX}/foo/profile.d/some.lib'"* ]]
  [[ "$output" != *"_shimmer_"* ]]

  stream="$output"
  run sh -c '
    _keep="alive"
    eval "$1"
    leaked_vars="$(set | grep "^_shimmer_" || true)"
    printf "LOADED=%s;KEEP=%s;VARS=<%s>\n" "${PL_LOADED:-no}" "${_keep}" "${leaked_vars}"
  ' _ "$stream"
  [ "$status" -eq 0 ]
  [ "$output" = "LOADED=yes;KEEP=alive;VARS=<>" ]
}

@test "profile_load__run deduplicates duplicate real_path entries" {
  printf 'PL_COUNT=$(( ${PL_COUNT:-0} + 1 ))\nexport PL_COUNT\n' > "${SANDBOX}/foo/profile.d/some.lib"
  link__apply "${SANDBOX}" "${TEST_DIR}/target" "profile.d"
  manifest_dir="${XDG_STATE_HOME}/shimmer"
  manifest__compile "${TEST_DIR}/target" "${SANDBOX}" "${XDG_STATE_HOME}" 1048576

  # Inject a duplicate P row pointing to the same canonical target and re-sign v1 header
  sig="$(manifest__compute_sig "${SANDBOX}/foo/profile.d/some.lib" 1048576)"
  payload="$(tail -n +2 "${manifest_dir}/manifest.tsv")
P	${SANDBOX}/foo/profile.d/some.lib	${sig}	profile.d/99--dup--foo--some.lib
"
  manifest__publish "${manifest_dir}/manifest.tsv" "${payload}"

  run profile_load__run "${XDG_STATE_HOME}" ""
  [ "$status" -eq 0 ]
  count="$(printf '%s\n' "$output" | grep -Fc "${SANDBOX}/foo/profile.d/some.lib")"
  [ "$count" -eq 1 ]
}

@test "profile_load__run halts on tampered manifest and rejects legacy sidecar" {
  link__apply "${SANDBOX}" "${TEST_DIR}/target" "profile.d"
  manifest_dir="${XDG_STATE_HOME}/shimmer"
  manifest__compile "${TEST_DIR}/target" "${SANDBOX}" "${XDG_STATE_HOME}" 1048576

  cp "${manifest_dir}/manifest.tsv" "${TEST_DIR}/tampered.tsv"
  printf 'P\t/malicious\t0:0:0\tprofile.d/bad\n' >> "${manifest_dir}/manifest.tsv"

  run --separate-stderr profile_load__run "${XDG_STATE_HOME}" ""
  [ "$status" -ne 0 ]
  [ "$output" = "return 1 2>/dev/null || exit 1" ]
  [[ "$stderr" == *"CRITICAL INTEGRITY TAMPER"* ]]

  cp "${TEST_DIR}/tampered.tsv" "${manifest_dir}/manifest.tsv"
  manifest_to_legacy "${manifest_dir}/manifest.tsv"

  run --separate-stderr profile_load__run "${XDG_STATE_HOME}" ""
  [ "$status" -ne 0 ]
  [ "$output" = "return 1 2>/dev/null || exit 1" ]
  [[ "$stderr" == *"shimmer cksum"* ]]
}

@test "profile_load__run honors halt, skip, warn, and degrades retired auto-update" {
  printf 'echo alpha\n' > "${SANDBOX}/foo/profile.d/some.lib"
  printf 'echo beta\n' > "${SANDBOX}/bar/profile.d/some.lib"
  link__apply "${SANDBOX}" "${TEST_DIR}/target" "profile.d"
  manifest_dir="${XDG_STATE_HOME}/shimmer"
  manifest__compile "${TEST_DIR}/target" "${SANDBOX}" "${XDG_STATE_HOME}" 1048576
  cp "${manifest_dir}/manifest.tsv" "${TEST_DIR}/manifest.before"

  # Modify foo script
  printf 'echo alpha-modified\n' > "${SANDBOX}/foo/profile.d/some.lib"

  # halt
  SHIMMER_INTEGRITY_MODE=halt run --separate-stderr profile_load__run "${XDG_STATE_HOME}" ""
  [ "$status" -ne 0 ]
  [ "$output" = "return 1 2>/dev/null || exit 1" ]
  [[ "$stderr" == *"Integrity mismatch"* ]]

  # skip
  SHIMMER_INTEGRITY_MODE=skip run --separate-stderr profile_load__run "${XDG_STATE_HOME}" ""
  [ "$status" -eq 0 ]
  [[ "$output" != *"${SANDBOX}/foo/profile.d/some.lib"* ]]
  [[ "$output" == *"${SANDBOX}/bar/profile.d/some.lib"* ]]
  [[ "$stderr" == *"skipped loading"* ]]

  # warn
  SHIMMER_INTEGRITY_MODE=warn run --separate-stderr profile_load__run "${XDG_STATE_HOME}" ""
  [ "$status" -eq 0 ]
  [[ "$output" == *"${SANDBOX}/foo/profile.d/some.lib"* ]]
  [[ "$stderr" == *"Integrity mismatch detected"* ]]

  # retired auto-update degrades to warn without modifying manifest.tsv
  SHIMMER_INTEGRITY_MODE=auto-update run --separate-stderr profile_load__run "${XDG_STATE_HOME}" ""
  [ "$status" -eq 0 ]
  [[ "$output" == *"${SANDBOX}/foo/profile.d/some.lib"* ]]
  [[ "$stderr" == *"auto-update is retired"* ]]
  [[ "$stderr" == *"shimmer cksum"* ]]
  cmp "${manifest_dir}/manifest.tsv" "${TEST_DIR}/manifest.before"
}

@test "profile_load__run supports prefix, glob, multi-filter OR, spaces, and scoped verification" {
  src00="${TEST_DIR}/src00"
  src50="${TEST_DIR}/src50"
  mkdir -p "${src00}/core/profile.d" "${src50}/pkg/profile.d" "${src50}/pkg/bin"
  printf 'echo p00\n' > "${src00}/core/profile.d/env.sh"
  printf 'echo alias\n' > "${src50}/pkg/profile.d/my aliases.sh"
  printf 'echo port8000\n' > "${src50}/pkg/profile.d/port8000.sh"
  printf 'echo broken\n' > "${src50}/pkg/profile.d/broken.sh"
  printf '#!/bin/sh\necho bin\n' > "${src50}/pkg/bin/tool"

  mkdir -p "${XDG_CONFIG_HOME}/shimmer"
  printf '[sources]\npath=%s sequence=0 prefix=home\npath=%s sequence=50 prefix=work\n' "${src00}" "${src50}" > "${XDG_CONFIG_HOME}/shimmer/sources.list"

  link__apply "" "${TEST_DIR}/target" "bin profile.d"
  manifest_dir="${XDG_STATE_HOME}/shimmer"
  manifest__compile "${TEST_DIR}/target" "" "${XDG_STATE_HOME}" 1048576

  # Dirty an unmatched profile and an unmatched bin file
  printf 'echo dirty\n' > "${src50}/pkg/profile.d/broken.sh"
  printf 'echo dirty-bin\n' > "${src50}/pkg/bin/tool"

  # Prefix "00" matches 00--home--core--env.sh only (not port8000.sh) and succeeds even in halt mode
  SHIMMER_INTEGRITY_MODE=halt run --separate-stderr profile_load__run "${XDG_STATE_HOME}" "'00'"
  [ "$status" -eq 0 ]
  [[ "$output" == *"${src00}/core/profile.d/env.sh"* ]]
  [[ "$output" != *"port8000.sh"* ]]
  [[ "$output" != *"broken.sh"* ]]
  [[ "$output" != *"my aliases.sh"* ]]

  # Glob "*alias*" matches "my aliases.sh" with space intact
  SHIMMER_INTEGRITY_MODE=halt run --separate-stderr profile_load__run "${XDG_STATE_HOME}" "'*alias*'"
  [ "$status" -eq 0 ]
  [[ "$output" == *". '${src50}/pkg/profile.d/my aliases.sh'"* ]]
  [[ "$output" != *"env.sh"* ]]

  # Multiple filters combine with OR in natural sorted order
  SHIMMER_INTEGRITY_MODE=halt run --separate-stderr profile_load__run "${XDG_STATE_HOME}" "'00' '*alias*'"
  [ "$status" -eq 0 ]
  [[ "$output" == *"${src00}/core/profile.d/env.sh"*"${src50}/pkg/profile.d/my aliases.sh"* ]]
  [[ "$output" != *"port8000.sh"* ]]

  # Tampered manifest still halts even when filtered
  printf 'P\t/malicious\t0:0:0\tprofile.d/bad\n' >> "${manifest_dir}/manifest.tsv"
  SHIMMER_INTEGRITY_MODE=halt run --separate-stderr profile_load__run "${XDG_STATE_HOME}" "'00'"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"CRITICAL INTEGRITY TAMPER"* ]]
}

@test "profile_load__run preserves quotes and runs pre/post hooks in isolated subshells" {
  name="both'\" quotes.sh"
  printf 'printf "loaded\\n"\nreturn 7\n' > "${SANDBOX}/foo/profile.d/${name}"
  link__apply "${SANDBOX}" "${TEST_DIR}/target" "profile.d"
  manifest__compile "${TEST_DIR}/target" "${SANDBOX}" "${XDG_STATE_HOME}" 1048576

  export SHIMMER_PROFILE_PRE_COMMAND='HOOK_LEAK=1; printf "pre:%s:%s\n" "$SHIMMER_HOOK_SCRIPT" "$SHIMMER_HOOK_TARGET"'
  export SHIMMER_PROFILE_POST_COMMAND='printf "post:%s:%s\n" "$SHIMMER_HOOK_TARGET" "$SHIMMER_HOOK_STATUS"'

  run profile_load__run "${XDG_STATE_HOME}" "'*quotes*'"
  [ "$status" -eq 0 ]
  stream="$output"

  run sh -c 'eval "$1"; printf "LEAK=%s;PRE=%s;STAT=%s\n" "${HOOK_LEAK:-no}" "${_shimmer_pre_hook_path:-}" "${_shimmer_status:-}"' _ "$stream"
  [ "$status" -eq 0 ]
  [[ "$output" == *"loaded"* ]]
  [[ "$output" == *"${SANDBOX}/foo/profile.d/${name}:7"* ]]
  [[ "$output" == *"LEAK=no;PRE=;STAT="* ]]
}

@test "profile_load__run emits timed and paused debug wrappers with clean teardown" {
  printf 'echo dbg-loaded\n' > "${SANDBOX}/foo/profile.d/some.lib"
  link__apply "${SANDBOX}" "${TEST_DIR}/target" "profile.d"
  manifest__compile "${TEST_DIR}/target" "${SANDBOX}" "${XDG_STATE_HOME}" 1048576

  # Unrecognized debug mode ignored
  SHIMMER_DEBUG_MODE=verbose run --separate-stderr profile_load__run "${XDG_STATE_HOME}" "'*foo--some.lib'"
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [[ "$output" != *"_shimmer_"* ]]

  # timed mode
  SHIMMER_DEBUG_MODE=timed run --separate-stderr profile_load__run "${XDG_STATE_HOME}" "'*foo--some.lib'"
  [ "$status" -eq 0 ]
  stream="$output"
  run sh -c '
    eval "$1"
    leaked_vars="$(set | grep "^_shimmer_" || true)"
    leaked_fn="$(command -v _shimmer_now _shimmer_diff _shimmer_debug_teardown || true)"
    printf "VARS=<%s>;FN=<%s>\n" "$leaked_vars" "$leaked_fn"
  ' _ "$stream"
  [ "$status" -eq 0 ]
  [[ "$output" == *"dbg-loaded"* ]]
  [[ "$output" =~ \[[0-9]+.*s\]\ \[[0-9a-fA-F]+\]\ profile\.d/ ]]
  [[ "$output" =~ \[[0-9]+.*s\ cksum\]\ \[[0-9]+.*s\ load\]\ \[[0-9]+.*s\ total\] ]]
  [[ "$output" == *"VARS=<>;FN=<>"* ]]

  # paused mode accept & cancel
  SHIMMER_DEBUG_MODE=paused run --separate-stderr profile_load__run "${XDG_STATE_HOME}" "'*foo--some.lib'"
  [ "$status" -eq 0 ]
  pstream="$output"

  run --separate-stderr sh -c 'printf "y\n" | sh -c '\''eval "$1"'\'' _ "$1"' _ "$pstream"
  [ "$status" -eq 0 ]
  [[ "$output" == *"dbg-loaded"* ]]
  [[ "$stderr" == *"continue paused? [Y]"* ]]

  run --separate-stderr sh -c '
    printf "n\n" | sh -c '\''
      run_load() { eval "$1"; }
      run_load "$1"
      rc=$?
      leaked_vars="$(set | grep "^_shimmer_" || true)"
      leaked_fn="$(command -v _shimmer_now _shimmer_diff _shimmer_debug_teardown || true)"
      printf "RC=%s;VARS=<%s>;FN=<%s>\n" "$rc" "$leaked_vars" "$leaked_fn"
    '\'' _ "$1"
  ' _ "$pstream"
  [ "$status" -eq 0 ]
  [[ "$output" == *"RC=1;VARS=<>;FN=<>"* ]]
  [[ "$output" != *"dbg-loaded"* ]]
  [[ "$stderr" == *"continue paused? [Y]"* ]]
}

@test "profile_load__run honors explicit state_dir and SHIMMER_MANIFEST_DIR override" {
  printf 'echo custom-state\n' > "${SANDBOX}/foo/profile.d/some.lib"
  link__apply "${SANDBOX}" "${TEST_DIR}/target" "profile.d"
  custom_state="${TEST_DIR}/custom-state"
  manifest__compile "${TEST_DIR}/target" "${SANDBOX}" "${custom_state}" 1048576

  run profile_load__run "${custom_state}" ""
  [ "$status" -eq 0 ]
  [[ "$output" == *"${SANDBOX}/foo/profile.d/some.lib"* ]]

  SHIMMER_MANIFEST_DIR="${custom_state}/shimmer" run profile_load__run "${TEST_DIR}/other-state" ""
  [ "$status" -eq 0 ]
  [[ "$output" == *"${SANDBOX}/foo/profile.d/some.lib"* ]]
}
