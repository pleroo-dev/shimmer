#!/usr/bin/env bats

load ../test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "clean session startup sources profile scripts when manifest matches cksum" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  echo 'export FOO_LOADED="yes"' >> "${SANDBOX}/foo/profile.d/some.lib"
  ./bin/shimmer cksum

  run "${SHIMMER_TEST_SHELL:-sh}" -c '
    export SHIMMER_MANIFEST_DIR="$1"
    eval "$("$2" profile-load)"
    printf "FOO=%s\n" "${FOO_LOADED:-}"
  ' _ "${TEST_DIR}/home/.local/state/shimmer" "${SANDBOX}/bin/shimmer"
  [ "$status" -eq 0 ]
  [ "$output" = "FOO=yes" ]
}

@test "bash process substitution . <(shimmer profile-load) loads profiles" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  printf 'export PSUB_LOADED="yes"\n' > "${SANDBOX}/foo/profile.d/some.lib"
  ./bin/shimmer apply

  run bash -c '
    export SHIMMER_MANIFEST_DIR="$1"
    . <("$2" profile-load)
    printf "PSUB=%s\n" "${PSUB_LOADED:-}"
  ' _ "${TEST_DIR}/home/.local/state/shimmer" "${SANDBOX}/bin/shimmer"
  [ "$status" -eq 0 ]
  [ "$output" = "PSUB=yes" ]
}

@test "profile-load does not touch caller environment variables in normal mode" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  run "${SHIMMER_TEST_SHELL:-sh}" -c '
    _type="caller_type"
    _target="caller_target"
    _rel="caller_rel"
    _dur="caller_dur"
    _arg="caller_arg"
    _bname="caller_bname"
    export SHIMMER_MANIFEST_DIR="$1"
    eval "$("$2" profile-load)"
    leaked="$(set | grep "^_shimmer_" || true)"
    printf "TYPE=%s;TARGET=%s;REL=%s;DUR=%s;ARG=%s;BNAME=%s;LEAK=<%s>\n" \
      "${_type}" "${_target}" "${_rel}" "${_dur}" "${_arg}" "${_bname}" "${leaked}"
  ' _ "${TEST_DIR}/home/.local/state/shimmer" "${SANDBOX}/bin/shimmer"
  [ "$status" -eq 0 ]
  [ "$output" = "TYPE=caller_type;TARGET=caller_target;REL=caller_rel;DUR=caller_dur;ARG=caller_arg;BNAME=caller_bname;LEAK=<>" ]
}

@test "missing manifest.tsv succeeds silently with empty output" {
  cd "${SANDBOX}"
  export SHIMMER_MANIFEST_DIR="${TEST_DIR}/nonexistent-manifest"

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer profile-load
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -z "$stderr" ]
}

@test "tampering with manifest halts session startup immediately" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply
  printf 'P\t/malicious\t0:0:0\tprofile.d/bad\n' >> "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer profile-load
  [ "$status" -ne 0 ]
  [ "$output" = "return 1 2>/dev/null || exit 1" ]
  [[ "$stderr" == *"CRITICAL INTEGRITY TAMPER"* ]]
}

@test "legacy manifest with valid sidecar is rejected with shimmer cksum guidance" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  ./bin/shimmer apply
  manifest="${XDG_STATE_HOME}/shimmer/manifest.tsv"
  manifest_to_legacy "$manifest"

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer profile-load
  [ "$status" -ne 0 ]
  [ "$output" = "return 1 2>/dev/null || exit 1" ]
  [[ "$stderr" == *"shimmer cksum"* ]]
}

@test "invalid new-format manifest with leftover valid sidecar is rejected" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  ./bin/shimmer apply
  manifest="${XDG_STATE_HOME}/shimmer/manifest.tsv"
  printf '# altered payload\n' >> "$manifest"
  cksum < "$manifest" | cut -d ' ' -f 1 > "${manifest%/*}/manifest.cksum"

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer profile-load
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"Invalid manifest snapshot"* ]]
}

@test "integrity mode halt aborts when profile script is modified" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply
  echo 'echo "tampered"' >> "${SANDBOX}/foo/profile.d/some.lib"

  export SHIMMER_INTEGRITY_MODE=halt
  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer profile-load
  expected_pfx="${TEST_DIR##*/}-sandbox"
  [ "$status" -ne 0 ]
  [ "$output" = "return 1 2>/dev/null || exit 1" ]
  [[ "$stderr" == *"Integrity mismatch on profile.d/50--${expected_pfx}--foo--some.lib"* ]]
}

@test "retired auto-update degrades to warn without modifying manifest" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  ./bin/shimmer apply
  manifest="${XDG_STATE_HOME}/shimmer/manifest.tsv"
  cp "$manifest" "${TEST_DIR}/before"
  printf 'echo "updated"\n' >> "${SANDBOX}/foo/profile.d/some.lib"

  export SHIMMER_INTEGRITY_MODE=auto-update SHIMMER_CI=1
  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer profile-load
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"auto-update is retired"* ]]
  [[ "$stderr" == *"Integrity mismatch detected"* ]]
  [[ "$output" == *". '${SANDBOX}/foo/profile.d/some.lib'"* ]]
  cmp "$manifest" "${TEST_DIR}/before"
}

@test "profile-load runs lock-free even when a writer lock exists on manifest.tsv" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  ./bin/shimmer apply
  manifest="${XDG_STATE_HOME}/shimmer/manifest.tsv"
  lock="${manifest%/*}/.manifest.tsv.shimmer-lock.d"
  mkdir "$lock"
  printf '%s\n' "$$" > "$lock/pid"

  # Writer is blocked by active lock
  run ./bin/shimmer cksum
  [ "$status" -ne 0 ]

  # profile-load still succeeds lock-free
  run "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer profile-load
  [ "$status" -eq 0 ]
  [[ "$output" == *". '${SANDBOX}/foo/profile.d/some.lib'"* ]]
}

@test "an interrupted publication keeps the previous snapshot readable" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  ./bin/shimmer apply
  manifest="${XDG_STATE_HOME}/shimmer/manifest.tsv"
  cp "$manifest" "${TEST_DIR}/before"
  mkdir "${TEST_DIR}/tools"
  cat > "${TEST_DIR}/tools/mv" <<'EOF'
#!/bin/sh
kill -TERM "$PPID"
exit 1
EOF
  chmod +x "${TEST_DIR}/tools/mv"

  run env PATH="${TEST_DIR}/tools:${PATH}" ./bin/shimmer cksum
  [ "$status" -ne 0 ]
  cmp "$manifest" "${TEST_DIR}/before"
  manifest_verify_snapshot "$manifest"
}

@test "a same-size edit with the original mtime fails content verification" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target" SHIMMER_INTEGRITY_MODE=halt
  profile="${SANDBOX}/foo/profile.d/some.lib"
  printf 'echo before\n' > "$profile"
  touch -t 202601020304 "$profile"
  ./bin/shimmer apply
  printf 'echo change\n' > "$profile"
  touch -t 202601020304 "$profile"

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer profile-load
  [ "$status" -ne 0 ]
  [ "$output" = "return 1 2>/dev/null || exit 1" ]
  [[ "$stderr" == *"Integrity mismatch"* ]]
}

@test "missing profiles are skipped without losing their signatures" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  printf 'echo later\n' > "${SANDBOX}/zee/profile.d/some.lib"
  ./bin/shimmer apply
  manifest="${XDG_STATE_HOME}/shimmer/manifest.tsv"
  missing="${SANDBOX}/foo/profile.d/some.lib"
  original="$(grep -F "$missing" "$manifest")"
  rm "$missing"

  for mode in warn skip auto-update halt; do
    run --separate-stderr env SHIMMER_INTEGRITY_MODE="$mode" \
      "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer profile-load
    [[ "$stderr" == *"missing"* ]]
    if [ "$mode" = halt ]; then
      [ "$status" -ne 0 ]
      [ "$output" = "return 1 2>/dev/null || exit 1" ]
    else
      [ "$status" -eq 0 ]
      [[ "$output" != *"$missing"* ]]
      [[ "$output" == *"${SANDBOX}/zee/profile.d/some.lib"* ]]
    fi
    [ "$(grep -F "$missing" "$manifest")" = "$original" ]
  done
}

@test "profile-load honors prefix and glob filters end-to-end" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  src00="${TEST_DIR}/src00"
  src50="${TEST_DIR}/src50"
  mkdir -p "${src00}/init/profile.d" "${src50}/pkg/profile.d"
  printf 'echo p00\n' > "${src00}/init/profile.d/core.sh"
  printf 'echo alias\n' > "${src50}/pkg/profile.d/aliases.sh"
  printf 'echo p8000\n' > "${src50}/pkg/profile.d/port8000.sh"

  ./bin/shimmer dir add "${src00}" sequence=0 prefix=home
  ./bin/shimmer dir add "${src50}" sequence=50 prefix=work

  # Dirty unmatched file to confirm scoped verification under halt mode
  printf 'echo dirty\n' > "${src50}/pkg/profile.d/port8000.sh"

  SHIMMER_INTEGRITY_MODE=halt run "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer profile-load 00 '*alias*'
  [ "$status" -eq 0 ]
  [[ "$output" == *"${src00}/init/profile.d/core.sh"*"${src50}/pkg/profile.d/aliases.sh"* ]]
  [[ "$output" != *"port8000.sh"* ]]
}

@test "debug telemetry outputs time duration when SHIMMER_DEBUG_MODE=timed" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  ./bin/shimmer apply

  run "${SHIMMER_TEST_SHELL:-sh}" -c '
    export SHIMMER_MANIFEST_DIR="$1"
    export SHIMMER_DEBUG_MODE=timed
    eval "$("$2" profile-load)"
  ' _ "${TEST_DIR}/home/.local/state/shimmer" "${SANDBOX}/bin/shimmer"
  [ "$status" -eq 0 ]
  [[ "$output" =~ \[[0-9]+.*s\]\ \[[0-9a-fA-F]+\]\ profile\.d/ ]]
  [[ "$output" =~ \[[0-9]+.*s\ cksum\]\ \[[0-9]+.*s\ load\]\ \[[0-9]+.*s\ total\] ]]
}

@test "unrecognized SHIMMER_DEBUG_MODE values including retired time and stutter are ignored" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  printf 'echo loaded-ok\n' > "${SANDBOX}/foo/profile.d/some.lib"
  ./bin/shimmer apply

  for bad_mode in time stutter verbose; do
    run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" -c '
      export SHIMMER_MANIFEST_DIR="$1"
      export SHIMMER_DEBUG_MODE="$2"
      eval "$("$3" profile-load)"
    ' _ "${TEST_DIR}/home/.local/state/shimmer" "${bad_mode}" "${SANDBOX}/bin/shimmer"
    [ "$status" -eq 0 ]
    [ "$output" = "loaded-ok" ]
    [ -z "$stderr" ]
  done
}

@test "paused debug mode proceeds on accept and tears down cleanly on cancel" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  printf 'echo paused-loaded\n' > "${SANDBOX}/foo/profile.d/some.lib"
  ./bin/shimmer apply

  stream="$(SHIMMER_DEBUG_MODE=paused "${SANDBOX}/bin/shimmer" profile-load)"

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" -c '
    printf "y\ny\ny\n" | "${1}" -c '\''eval "$1"'\'' _ "$2"
  ' _ "${SHIMMER_TEST_SHELL:-sh}" "$stream"
  [ "$status" -eq 0 ]
  [[ "$output" == *"paused-loaded"* ]]
  [[ "$stderr" == *"continue paused? [Y]"* ]]

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" -c '
    printf "n\n" | "${1}" -c '\''
      run_load() { eval "$1"; }
      run_load "$1"
      rc=$?
      leaked_vars="$(set | grep "^_shimmer_" || true)"
      leaked_fn="$(command -v _shimmer_now _shimmer_diff _shimmer_debug_teardown || true)"
      printf "RC=%s\nVARS=<%s>\nFN=<%s>\n" "$rc" "$leaked_vars" "$leaked_fn"
    '\'' _ "$2"
  ' _ "${SHIMMER_TEST_SHELL:-sh}" "$stream"
  [ "$status" -eq 0 ]
  [[ "$output" == *"RC=1"* ]]
  [[ "$output" == *"VARS=<>"* ]]
  [[ "$output" == *"FN=<>"* ]]
  [[ "$output" != *"paused-loaded"* ]]
  [[ "$stderr" == *"continue paused? [Y]"* ]]
}

@test "sequence ordering in sources.list governs startup load order and skips duplicates" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  src_late="${TEST_DIR}/src_late"
  src_early="${TEST_DIR}/src_early"
  mkdir -p "${src_late}/alpha/profile.d" "${src_early}/zeta/profile.d"
  printf 'ORDER="${ORDER:-} late"; export ORDER\n' > "${src_late}/alpha/profile.d/run.sh"
  printf 'ORDER="${ORDER:-} early"; export ORDER\n' > "${src_early}/zeta/profile.d/run.sh"

  ./bin/shimmer dir add "${src_late}" sequence=80 prefix=late
  ./bin/shimmer dir add "${src_early}" sequence=10 prefix=early

  [ -L "${TARGET_DIR}/profile.d/10--early--zeta--run.sh" ]
  [ -L "${TARGET_DIR}/profile.d/80--late--alpha--run.sh" ]

  ln -s "../../src_early/zeta/profile.d/run.sh" "${TARGET_DIR}/profile.d/95--dup--zeta--run.sh"
  run --separate-stderr ./bin/shimmer cksum
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"Skipping duplicate profile.d target"* ]]

  run "${SHIMMER_TEST_SHELL:-sh}" -c '
    export SHIMMER_MANIFEST_DIR="$1"
    eval "$("$2" profile-load)"
    printf "RESULT=%s\n" "${ORDER}"
  ' _ "${TEST_DIR}/home/.local/state/shimmer" "${SANDBOX}/bin/shimmer"
  [ "$status" -eq 0 ]
  [ "$output" = "RESULT= early late" ]
}

@test "shimmer cksum with GNU stat on Darwin verifies cleanly in fresh BSD-stat and inherited-gnubin shells" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  real_stat="$(command -v stat)"
  bsd_bin="${TEST_DIR}/bsd_bin"
  gnu_bin="${TEST_DIR}/gnubin"
  mkdir -p "${bsd_bin}" "${gnu_bin}"

  real_meta_script="${TEST_DIR}/real_meta.sh"
  cat <<EOF > "${real_meta_script}"
#!/bin/sh
out="\$("${real_stat}" -c '%Y:%s' "\$1" 2>/dev/null || "${real_stat}" -f '%m:%z' "\$1")"
printf '%s\n' "\${out}"
EOF
  chmod +x "${real_meta_script}"

  cat <<'EOF' > "${bsd_bin}/uname"
#!/bin/sh
printf 'Darwin\n'
EOF
  chmod +x "${bsd_bin}/uname"

  cat <<EOF > "${bsd_bin}/stat"
#!/bin/sh
if [ "\$1" = "-c" ]; then
  printf 'stat: illegal option -- c\n' >&2
  exit 1
fi
if [ "\$1" = "-f" ] && [ "\$2" = "%m:%z" ]; then
  exec "${real_meta_script}" "\$3"
fi
exit 1
EOF
  chmod +x "${bsd_bin}/stat"

  cat <<EOF > "${gnu_bin}/stat"
#!/bin/sh
if [ "\$1" = "-c" ] && [ "\$2" = "%Y:%s" ]; then
  exec "${real_meta_script}" "\$3"
fi
if [ "\$1" = "-f" ]; then
  printf '  File: "%s"\n    ID: 484a84b8 Namelen: 255 Type: apfs\nBlock size: 4096\n' "\$3"
  exit 1
fi
exit 1
EOF
  chmod +x "${gnu_bin}/stat"

  early_src="${TEST_DIR}/laptop_lnk"
  mkdir -p "${early_src}/profile.d" "${SANDBOX}/foo/bin"
  cat <<EOF > "${early_src}/profile.d/00-export-path.sh"
PATH="${gnu_bin}:\${PATH}"
export PATH
export GNUBIN_ACTIVE="yes"
EOF
  printf '%128s' 'B' > "${SANDBOX}/foo/bin/large-app-bin"
  chmod +x "${SANDBOX}/foo/bin/large-app-bin"

  orig_path="${PATH}"
  export SHIMMER_MAX_CKSUM=64

  PATH="${bsd_bin}:${orig_path}" ./bin/shimmer dir add "${SANDBOX}" sequence=50
  PATH="${bsd_bin}:${orig_path}" ./bin/shimmer dir add "${early_src}" sequence=0 prefix=laptop

  grep -Eq '^B	.*/large-app-bin	[0-9]+:128:	bin/large-app-bin$' "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"

  run --separate-stderr env PATH="${gnu_bin}:${bsd_bin}:${orig_path}" SHIMMER_MAX_CKSUM=64 ./bin/shimmer cksum
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" -c '
    export PATH="$1"
    export SHIMMER_MANIFEST_DIR="$2"
    export SHIMMER_MAX_CKSUM=64
    eval "$("$3" profile-load)"
    printf "GNUBIN=%s;STAT=%s\n" "${GNUBIN_ACTIVE:-no}" "$(command -v stat)"
  ' _ "${bsd_bin}:${orig_path}" "${TEST_DIR}/home/.local/state/shimmer" "${SANDBOX}/bin/shimmer"
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ "$output" = "GNUBIN=yes;STAT=${gnu_bin}/stat" ]

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" -c '
    export PATH="$1"
    export SHIMMER_MANIFEST_DIR="$2"
    export SHIMMER_MAX_CKSUM=64
    eval "$("$3" profile-load)"
    printf "SUBSHELL_OK=%s\n" "${GNUBIN_ACTIVE:-no}"
  ' _ "${gnu_bin}:${bsd_bin}:${orig_path}" "${TEST_DIR}/home/.local/state/shimmer" "${SANDBOX}/bin/shimmer"
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ "$output" = "SUBSHELL_OK=yes" ]
}

@test "profile-load --state-dir overrides default manifest directory" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  custom_state="${TEST_DIR}/custom-state"
  mkdir -p "${custom_state}"
  ./bin/shimmer apply --state-dir="${custom_state}"

  run "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer profile-load --state-dir="${custom_state}"
  [ "$status" -eq 0 ]
  [[ "$output" == *". '${SANDBOX}/foo/profile.d/some.lib'"* ]]

  run "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer --state-dir="${custom_state}" --mode=profile-load
  [ "$status" -eq 0 ]
  [[ "$output" == *". '${SANDBOX}/foo/profile.d/some.lib'"* ]]
}
