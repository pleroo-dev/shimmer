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

  # Add marker variable to foo--some.lib
  echo 'export FOO_LOADED="yes"' >> "${SANDBOX}/foo/profile.d/some.lib"
  ./bin/shimmer cksum

  run bash -c "
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    source '${SANDBOX}/profile.d/load-manifest.sh'
    echo \"FOO=\$FOO_LOADED\"
  "
  [ "$status" -eq 0 ]
  [[ "$output" =~ "FOO=yes" ]]
}

@test "manifest loader teardown does not unset caller environment variables" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply
  ./bin/shimmer cksum

  run bash -c "
    _type='caller_type'
    _target='caller_target'
    _rel='caller_rel'
    _dur='caller_dur'
    _arg='caller_arg'
    _bname='caller_bname'
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    source '${SANDBOX}/profile.d/load-manifest.sh'
    echo \"TYPE=\${_type};TARGET=\${_target};REL=\${_rel};DUR=\${_dur};ARG=\${_arg};BNAME=\${_bname}\"
  "
  [ "$status" -eq 0 ]
  [ "$output" = "TYPE=caller_type;TARGET=caller_target;REL=caller_rel;DUR=caller_dur;ARG=caller_arg;BNAME=caller_bname" ]
}

@test "tampering with manifest halts session startup immediately" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  # Tamper with the payload without updating the embedded checksum.
  echo "P	/malicious	0:0:0	profile.d/bad" >> "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"

  run --separate-stderr bash -c "
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    source '${SANDBOX}/profile.d/load-manifest.sh'
  "
  [ "$status" -ne 0 ]
  [[ "$stderr" =~ "CRITICAL INTEGRITY TAMPER" ]]
}

@test "integrity mode halt aborts when profile script is modified" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  # Modify source file behind manifest
  echo 'echo "tampered"' >> "${SANDBOX}/foo/profile.d/some.lib"

  run --separate-stderr bash -c "
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    export SHIMMER_INTEGRITY_MODE=halt
    source '${SANDBOX}/profile.d/load-manifest.sh'
  "
  expected_pfx="${TEST_DIR##*/}-sandbox"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"Integrity mismatch on profile.d/50--${expected_pfx}--foo--some.lib"* ]]
}

@test "integrity mode auto-update updates manifest in CI session" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  # Modify source file
  echo 'echo "updated in ci"' >> "${SANDBOX}/foo/profile.d/some.lib"

  run --separate-stderr bash -c "
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    export SHIMMER_INTEGRITY_MODE=auto-update
    export SHIMMER_CI=1
    source '${SANDBOX}/profile.d/load-manifest.sh'
  "
  [ "$status" -eq 0 ]
  [[ "$stderr" =~ "Integrity mismatch detected and updated" ]]

  manifest_verify_snapshot "${XDG_STATE_HOME}/shimmer/manifest.tsv"
}

@test "loader migrates a legacy pair without inventing a target binding" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  ./bin/shimmer apply
  manifest="${XDG_STATE_HOME}/shimmer/manifest.tsv"
  manifest_to_legacy "$manifest"
  printf 'echo migrated\n' > "${SANDBOX}/foo/profile.d/some.lib"

  export SHIMMER_INTEGRITY_MODE=auto-update SHIMMER_CI=1
  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" -c '. "$1"' sh "${SANDBOX}/profile.d/load-manifest.sh"
  [ "$status" -eq 0 ]
  [ "$output" = migrated ]
  manifest_verify_snapshot "$manifest"
  [ "$(sed -n '3p' "$manifest")" = $'#target\t' ]

  export SHIMMER_INTEGRITY_MODE=halt
  run "${SHIMMER_TEST_SHELL:-sh}" -c '. "$1"' sh "${SANDBOX}/profile.d/load-manifest.sh"
  [ "$status" -eq 0 ]
  [ "$output" = migrated ]
}

@test "a valid sidecar cannot rescue an invalid new-format snapshot" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  ./bin/shimmer apply
  manifest="${XDG_STATE_HOME}/shimmer/manifest.tsv"
  printf '# altered payload\n' >> "$manifest"
  cksum < "$manifest" | cut -d ' ' -f 1 > "${manifest%/*}/manifest.cksum"

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" -c '. "$1"' sh "${SANDBOX}/profile.d/load-manifest.sh"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"Invalid manifest snapshot"* ]]
}

@test "a busy manifest writer leaves loader auto-update in warn mode" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  ./bin/shimmer apply
  manifest="${XDG_STATE_HOME}/shimmer/manifest.tsv"
  cp "$manifest" "${TEST_DIR}/before"
  lock="${manifest%/*}/.manifest.tsv.shimmer-lock.d"
  mkdir "$lock"
  printf '%s\n' "$$" > "$lock/pid"
  printf 'echo changed\n' > "${SANDBOX}/foo/profile.d/some.lib"

  run ./bin/shimmer cksum
  [ "$status" -ne 0 ]
  export SHIMMER_INTEGRITY_MODE=auto-update SHIMMER_CI=1
  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" -c '. "$1"' sh "${SANDBOX}/profile.d/load-manifest.sh"
  [ "$status" -eq 0 ]
  [ "$output" = changed ]
  [[ "$stderr" == *"could not publish"* ]]
  cmp "$manifest" "${TEST_DIR}/before"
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

@test "auto-update cannot replace a snapshot published during verification" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  ./bin/shimmer apply
  default_manifest="${XDG_STATE_HOME}/shimmer/manifest.tsv"
  cp "$default_manifest" "${TEST_DIR}/default-snapshot"
  export TARGET_DIR="${TEST_DIR}/custom-target" SHIMMER_MANIFEST_DIR="${TEST_DIR}/custom-manifest"
  ./bin/shimmer apply
  export RACE_CLI="${SANDBOX}/bin/shimmer"
  export RACE_PROFILE="${SANDBOX}/foo/profile.d/some.lib"
  export RACE_MANIFEST="${SHIMMER_MANIFEST_DIR}/manifest.tsv"
  export RACE_WINNER="${TEST_DIR}/winner"
  export RACE_STAT="$(command -v stat)" RACE_PATH="${PATH}"
  printf 'echo first-change\n' > "$RACE_PROFILE"
  mkdir "${TEST_DIR}/tools"
  cat > "${TEST_DIR}/tools/stat" <<'EOF'
#!/bin/sh
set -eu
for arg; do
  if test "$arg" = "$RACE_PROFILE" && ! test -f "$RACE_WINNER"; then
    PATH="$RACE_PATH" "$RACE_CLI" cksum
    cp "$RACE_MANIFEST" "$RACE_WINNER"
    printf 'echo second-change\n' > "$RACE_PROFILE"
  fi
done
exec "$RACE_STAT" "$@"
EOF
  chmod +x "${TEST_DIR}/tools/stat"

  run --separate-stderr env SHIMMER_INTEGRITY_MODE=auto-update SHIMMER_CI=1 PATH="${TEST_DIR}/tools:${PATH}" \
    "${SHIMMER_TEST_SHELL:-sh}" -c '. "$1"' sh "${SANDBOX}/profile.d/load-manifest.sh"
  [ "$status" -eq 0 ]
  [ "$output" = second-change ]
  [[ "$stderr" == *"could not publish"* ]]
  cmp "$RACE_MANIFEST" "$RACE_WINNER"
  cmp "$default_manifest" "${TEST_DIR}/default-snapshot"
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

  run --separate-stderr "${SHIMMER_TEST_SHELL:-sh}" -c '. "$1"' sh "${SANDBOX}/profile.d/load-manifest.sh"
  [ "$status" -ne 0 ]
  [ -z "$output" ]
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

  for mode in warn auto-update halt; do
    run --separate-stderr env SHIMMER_INTEGRITY_MODE="$mode" SHIMMER_CI=1 \
      "${SHIMMER_TEST_SHELL:-sh}" -c '. "$1"' sh "${SANDBOX}/profile.d/load-manifest.sh"
    [[ "$stderr" == *"missing"* ]]
    if [ "$mode" = halt ]; then
      [ "$status" -ne 0 ]
      [ -z "$output" ]
    else
      [ "$status" -eq 0 ]
      [[ "$output" == *"later"* ]]
    fi
    [ "$(grep -F "$missing" "$manifest")" = "$original" ]
    printf 'echo later-updated\n' > "${SANDBOX}/zee/profile.d/some.lib"
  done
}

@test "debug telemetry outputs time duration when SHIMMER_DEBUG_MODE=timed" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  run bash -c "
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    export SHIMMER_DEBUG_MODE=timed
    source '${SANDBOX}/profile.d/load-manifest.sh'
  "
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
    run --separate-stderr bash -c "
      export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
      export SHIMMER_DEBUG_MODE='${bad_mode}'
      source '${SANDBOX}/profile.d/load-manifest.sh'
    "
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

  run --separate-stderr bash -c '
    export SHIMMER_MANIFEST_DIR="$1"
    export SHIMMER_DEBUG_MODE=paused
    printf "y\ny\ny\n" | bash -c ". \"$2\""
  ' _ "${TEST_DIR}/home/.local/state/shimmer" "${SANDBOX}/profile.d/load-manifest.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"paused-loaded"* ]]
  [[ "$stderr" == *"continue paused? [Y]"* ]]

  run --separate-stderr bash -c '
    export SHIMMER_MANIFEST_DIR="$1"
    export SHIMMER_DEBUG_MODE=paused
    printf "n\n" | sh -c '\''
      . "$1"
      rc=$?
      leaked_vars="$(set | grep "^_shimmer_" || true)"
      leaked_fn="$(command -v _shimmer_quote_word _shimmer_teardown _shimmer_stat_meta || true)"
      printf "RC=%s\nVARS=<%s>\nFN=<%s>\n" "$rc" "$leaked_vars" "$leaked_fn"
    '\'' _ "$2"
  ' _ "${TEST_DIR}/home/.local/state/shimmer" "${SANDBOX}/profile.d/load-manifest.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"RC=1"* ]]
  [[ "$output" == *"VARS=<>"* ]]
  [[ "$output" == *"FN=<>"* ]]
  [[ "$output" != *"paused-loaded"* ]]
  [[ "$stderr" == *"continue paused? [Y]"* ]]
}

@test "sourcing load-manifest in POSIX sh directly loads profile scripts" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  echo 'export POSIX_SH_LOADED="yes"' >> "${SANDBOX}/foo/profile.d/some.lib"
  ./bin/shimmer cksum

  run sh -c "
    unset BASH_VERSION
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    . '${SANDBOX}/profile.d/load-manifest.sh'
    echo \"POSIX=\$POSIX_SH_LOADED\"
  "
  [ "$status" -eq 0 ]
  [[ "$output" =~ "POSIX=yes" ]]
}

@test "auto-update degrades to warn when manifest.cksum is not writable" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply
  manifest_to_legacy "${XDG_STATE_HOME}/shimmer/manifest.tsv"

  # Modify source file
  echo 'echo "tampered"' >> "${SANDBOX}/foo/profile.d/some.lib"

  manifest_cksum="${TEST_DIR}/home/.local/state/shimmer/manifest.cksum"
  orig_ck="$(cat "${manifest_cksum}")"
  chmod 444 "${manifest_cksum}"

  run --separate-stderr bash -c "
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    export SHIMMER_INTEGRITY_MODE=auto-update
    export SHIMMER_CI=1
    source '${SANDBOX}/profile.d/load-manifest.sh'
  "
  chmod 644 "${manifest_cksum}"
  [ "$status" -eq 0 ]
  [[ "$stderr" =~ "Integrity mismatch detected" ]]
  [[ ! "$stderr" =~ "updated" ]]
  [ "$(cat "${manifest_cksum}")" = "${orig_ck}" ]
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

  # Even though alpha < zeta alphabetically, sequence 10 must load before sequence 80
  [ -L "${TARGET_DIR}/profile.d/10--early--zeta--run.sh" ]
  [ -L "${TARGET_DIR}/profile.d/80--late--alpha--run.sh" ]

  # Create a manual duplicate symlink in profile.d pointing to early script and re-cksum
  ln -s "../../src_early/zeta/profile.d/run.sh" "${TARGET_DIR}/profile.d/95--dup--zeta--run.sh"
  run --separate-stderr ./bin/shimmer cksum
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"Skipping duplicate profile.d target"* ]]

  run sh -c "
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    . '${SANDBOX}/profile.d/load-manifest.sh'
    printf 'RESULT=%s\n' \"\${ORDER}\"
  "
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

  # Helper reading real mtime:size portably using host stat
  real_meta_script="${TEST_DIR}/real_meta.sh"
  cat <<EOF > "${real_meta_script}"
#!/bin/sh
out="\$("${real_stat}" -c '%Y:%s' "\$1" 2>/dev/null || "${real_stat}" -f '%m:%z' "\$1")"
printf '%s\n' "\${out}"
EOF
  chmod +x "${real_meta_script}"

  # Simulate Darwin kernel on both pre-startup and post-startup PATH
  cat <<'EOF' > "${bsd_bin}/uname"
#!/bin/sh
printf 'Darwin\n'
EOF
  chmod +x "${bsd_bin}/uname"

  # BSD /usr/bin/stat: supports -f '%m:%z', rejects -c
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

  # GNU /opt/homebrew/gnubin/stat: supports -c '%Y:%s'; -f means --file-system (multi-line output)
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

  # Add a sequence=00 profile.d script that prepends gnubin to PATH and a >max-cksum binary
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

  # 1. Register sources under initial BSD-stat PATH
  PATH="${bsd_bin}:${orig_path}" ./bin/shimmer dir add "${SANDBOX}" sequence=50
  PATH="${bsd_bin}:${orig_path}" ./bin/shimmer dir add "${early_src}" sequence=0 prefix=laptop

  # Confirm large binary recorded metadata-only signature (omitted CRC)
  grep -Eq '^B	.*/large-app-bin	[0-9]+:128:	bin/large-app-bin$' "${TEST_DIR}/home/.local/state/shimmer/manifest.tsv"

  # 2. Run shimmer cksum in an active shell where 00-export-path.sh put gnubin ahead of bsd_bin on Darwin
  run --separate-stderr env PATH="${gnu_bin}:${bsd_bin}:${orig_path}" SHIMMER_MAX_CKSUM=64 ./bin/shimmer cksum
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]

  # 3. Immediately open a brand-new terminal starting with fresh BSD-stat PATH (before 00-export-path.sh runs)
  run --separate-stderr sh -c "
    export PATH='${bsd_bin}:${orig_path}'
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    export SHIMMER_MAX_CKSUM=64
    . '${SANDBOX}/profile.d/load-manifest.sh'
    printf 'GNUBIN=%s;STAT=%s\n' \"\${GNUBIN_ACTIVE:-no}\" \"\$(command -v stat)\"
  "
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ "$output" = "GNUBIN=yes;STAT=${gnu_bin}/stat" ]

  # 4. Open an interactive subshell that already inherits gnubin on PATH on Darwin (verifying >max-cksum binary too)
  run --separate-stderr sh -c "
    export PATH='${gnu_bin}:${bsd_bin}:${orig_path}'
    export SHIMMER_MANIFEST_DIR='${TEST_DIR}/home/.local/state/shimmer'
    export SHIMMER_MAX_CKSUM=64
    . '${SANDBOX}/profile.d/load-manifest.sh'
    printf 'SUBSHELL_OK=%s\n' \"\${GNUBIN_ACTIVE:-no}\"
  "
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  [ "$output" = "SUBSHELL_OK=yes" ]
}

@test "loader leaks no _shimmer_* variables or functions across all exit paths" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  printf 'echo normal-ok\n' > "${SANDBOX}/foo/profile.d/some.lib"
  ./bin/shimmer apply

  manifest_dir="${TEST_DIR}/home/.local/state/shimmer"
  manifest="${manifest_dir}/manifest.tsv"
  cp "${manifest}" "${TEST_DIR}/manifest.valid"
  cp "${SANDBOX}/foo/profile.d/some.lib" "${TEST_DIR}/some.lib.valid"

  check_clean_teardown='
    . "$1"
    rc=$?
    leaked_vars="$(set | grep "^_shimmer_" || true)"
    leaked_fn=""
    for fn in \
      _shimmer_capture _shimmer_publish _shimmer_clear_snapshot _shimmer_is_writable \
      _shimmer_now _shimmer_diff _shimmer_stat_meta _shimmer_quote_word \
      _shimmer_detect_invocation _shimmer_init_state _shimmer_gate_auto_update \
      _shimmer_verify_entries _shimmer_emit_eval_entry _shimmer_source_entry \
      _shimmer_process_queue _shimmer_emit_summary _shimmer_run _shimmer_teardown; do
      if command -v "$fn" >/dev/null 2>&1; then
        leaked_fn="${leaked_fn}${fn} "
      fi
    done
    printf "RC=%s\nVARS=<%s>\nFN=<%s>\n" "$rc" "$leaked_vars" "$leaked_fn"
  '

  # 1. Normal completion
  run --separate-stderr env SHIMMER_MANIFEST_DIR="${manifest_dir}" \
    "${SHIMMER_TEST_SHELL:-sh}" -c "${check_clean_teardown}" _ "${SANDBOX}/profile.d/load-manifest.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"RC=0"* ]]
  [[ "$output" == *"VARS=<>"* ]]
  [[ "$output" == *"FN=<>"* ]]

  # 2. Paused mode cancellation
  run --separate-stderr bash -c '
    export SHIMMER_MANIFEST_DIR="$1"
    export SHIMMER_DEBUG_MODE=paused
    printf "n\n" | "${SHIMMER_TEST_SHELL:-sh}" -c "$2" _ "$3"
  ' _ "${manifest_dir}" "${check_clean_teardown}" "${SANDBOX}/profile.d/load-manifest.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"RC=1"* ]]
  [[ "$output" == *"VARS=<>"* ]]
  [[ "$output" == *"FN=<>"* ]]

  # 3. Integrity mismatch halt
  echo 'echo tampered' >> "${SANDBOX}/foo/profile.d/some.lib"
  run --separate-stderr env SHIMMER_MANIFEST_DIR="${manifest_dir}" SHIMMER_INTEGRITY_MODE=halt \
    "${SHIMMER_TEST_SHELL:-sh}" -c "${check_clean_teardown}" _ "${SANDBOX}/profile.d/load-manifest.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"RC=1"* ]]
  [[ "$output" == *"VARS=<>"* ]]
  [[ "$output" == *"FN=<>"* ]]
  cp "${TEST_DIR}/some.lib.valid" "${SANDBOX}/foo/profile.d/some.lib"

  # 4. Manifest tamper halt
  printf 'P\t/malicious\t0:0:0\tprofile.d/bad\n' >> "${manifest}"
  run --separate-stderr env SHIMMER_MANIFEST_DIR="${manifest_dir}" \
    "${SHIMMER_TEST_SHELL:-sh}" -c "${check_clean_teardown}" _ "${SANDBOX}/profile.d/load-manifest.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"RC=1"* ]]
  [[ "$output" == *"VARS=<>"* ]]
  [[ "$output" == *"FN=<>"* ]]
  cp "${TEST_DIR}/manifest.valid" "${manifest}"
}
