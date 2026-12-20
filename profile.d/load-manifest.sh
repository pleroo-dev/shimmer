#!/usr/bin/env sh
# shellcheck disable=SC2016,SC2317 # Literal eval-stream strings and sourced-mode return/exit fallbacks are intentional.
# Shimmer session manifest loader
# Sourced in shell startup to validate and load package profile scripts

# SYNC CONTRACT: Keep manifest v1 header verification in sync with manifest__ownership in lib/manifest.sh.
_shimmer_capture() {
  _shimmer_snapshot="$(mktemp "${TMPDIR:-/tmp}/shimmer-manifest.XXXXXX")" || return 1
  cat "${_shimmer_manifest_file}" >"${_shimmer_snapshot}" || return 1
  IFS= read -r _shimmer_header <"${_shimmer_snapshot}" || return 1
  case "${_shimmer_header}" in
    '#shimmer-manifest-v1	'*)
      _shimmer_expected_manifest_cksum="${_shimmer_header#*'	'}"
      _shimmer_actual_manifest_cksum="$(tail -n +2 "${_shimmer_snapshot}" | cksum)" || return 1
      _shimmer_payload_header="$(sed -n '2p' "${_shimmer_snapshot}")" || return 1
      test "${_shimmer_payload_header}" = "${_shimmer_columns}" || return 1
      _shimmer_binding="$(sed -n '3p' "${_shimmer_snapshot}")" || return 1
      case "${_shimmer_binding}" in '#target	'*) ;; *) return 1 ;; esac
      ;;
    "${_shimmer_columns}")
      _shimmer_legacy=1
      if test ! -f "${_shimmer_manifest_cksum_file}"; then
        _shimmer_manifest_cksum_file="${_shimmer_manifest_dir}/manifest.hash"
      fi
      read -r _shimmer_expected_manifest_cksum _shimmer_unused <"${_shimmer_manifest_cksum_file}" || return 1
      _shimmer_actual_manifest_cksum="$(cksum <"${_shimmer_snapshot}")" || return 1
      ;;
    *) return 1 ;;
  esac
  test "${_shimmer_actual_manifest_cksum%% *}" = "${_shimmer_expected_manifest_cksum}"
}

# SYNC CONTRACT: Keep lock path/guard protocol in sync with lock__path and _lock__guard in lib/lock.sh.
_shimmer_publish() (
  # The CLI takes this guard before acquiring or releasing its manifest lock.
  # Hold it for the whole short compare-and-publish so no CLI writer can enter.
  _shimmer_lock="${_shimmer_manifest_dir}/.manifest.tsv.shimmer-lock.d"
  if test -e "${_shimmer_lock}.guard" || test -L "${_shimmer_lock}.guard"; then return 1; fi
  (
    umask 077
    set -C
    printf '%s\n' "$$" >"${_shimmer_lock}.guard"
  ) 2>/dev/null || return 1
  _shimmer_tmp=""
  trap 'test -z "${_shimmer_tmp}" || rm -f "${_shimmer_tmp}"; rm -f "${_shimmer_lock}.guard"' EXIT
  trap 'exit 1' HUP INT TERM
  if test -e "${_shimmer_lock}" || test -L "${_shimmer_lock}" ||
    test -L "${_shimmer_manifest_file}" ||
    ! cmp -s "${_shimmer_snapshot}" "${_shimmer_manifest_file}"; then
    return 1
  fi
  _shimmer_tmp="$(mktemp "${_shimmer_manifest_file}.tmp.XXXXXX")" || return 1
  _shimmer_payload="${_shimmer_columns}
${_shimmer_binding}
${_shimmer_updated_manifest}"
  _shimmer_ck="$(printf '%s' "${_shimmer_payload}" | cksum)" || return 1
  {
    printf '#shimmer-manifest-v1\t%s\n' "${_shimmer_ck%% *}" &&
      printf '%s' "${_shimmer_payload}"
  } >"${_shimmer_tmp}" && mv -f "${_shimmer_tmp}" "${_shimmer_manifest_file}"
)

_shimmer_clear_snapshot() {
  if test -n "${_shimmer_snapshot:-}"; then
    rm -f "${_shimmer_snapshot}"
  fi
  unset _shimmer_snapshot _shimmer_columns _shimmer_binding _shimmer_legacy
  unset _shimmer_header _shimmer_unused _shimmer_payload_header
  unset -f _shimmer_capture _shimmer_publish _shimmer_clear_snapshot
}

# SYNC CONTRACT: Keep stat flag probing and numeric validation in sync with _manifest__stat_meta in lib/manifest.sh.
_shimmer_stat_meta() {
  _shimmer_sm_file="${1:-}"
  _shimmer_meta=""
  _shimmer_sm_out=""

  if test -n "${_shimmer_stat_flag}" && test -n "${_shimmer_stat_fmt}"; then
    _shimmer_sm_out="$(stat "${_shimmer_stat_flag}" "${_shimmer_stat_fmt}" "${_shimmer_sm_file}" 2>/dev/null || true)"
    case "${_shimmer_sm_out}" in
      [0-9]*:[0-9]*)
        case "${_shimmer_sm_out}" in
          *:*:* | *[!0-9:]*) ;;
          *)
            _shimmer_meta="${_shimmer_sm_out}"
            return 0
            ;;
        esac
        ;;
    esac
  fi

  _shimmer_sm_out="$(stat -c '%Y:%s' "${_shimmer_sm_file}" 2>/dev/null || true)"
  case "${_shimmer_sm_out}" in
    [0-9]*:[0-9]*)
      case "${_shimmer_sm_out}" in
        *:*:* | *[!0-9:]*) ;;
        *)
          _shimmer_stat_flag="-c"
          _shimmer_stat_fmt='%Y:%s'
          _shimmer_meta="${_shimmer_sm_out}"
          return 0
          ;;
      esac
      ;;
  esac

  _shimmer_sm_out="$(stat -f '%m:%z' "${_shimmer_sm_file}" 2>/dev/null || true)"
  case "${_shimmer_sm_out}" in
    [0-9]*:[0-9]*)
      case "${_shimmer_sm_out}" in
        *:*:* | *[!0-9:]*) ;;
        *)
          _shimmer_stat_flag="-f"
          _shimmer_stat_fmt='%m:%z'
          _shimmer_meta="${_shimmer_sm_out}"
          return 0
          ;;
      esac
      ;;
  esac

  return 1
}

_shimmer_now() {
  if test "${_shimmer_has_hires}" -eq 1; then
    date +%s%N
  else
    date +%s
  fi
}

_shimmer_diff() {
  awk -v s="${1}" -v e="${2}" -v hires="${_shimmer_has_hires}" 'BEGIN {
    if (hires == 1) {
      printf "%.3fs\n", (e - s) / 1000000000
    } else {
      printf "%ds\n", (e - s)
    }
  }'
}

_shimmer_quote_word() (
  printf "'"
  _shimmer_word="$1"
  while :; do
    case "${_shimmer_word}" in
      *"'"*)
        printf '%s%s' "${_shimmer_word%%"'"*}" "'\\''"
        _shimmer_word="${_shimmer_word#*"'"}"
        ;;
      *) break ;;
    esac
  done
  printf "%s'" "${_shimmer_word}"
)

_shimmer_detect_invocation() {
  _shimmer_caller_zero="$1"
  shift
  _shimmer_eval_mode=0
  if test "${SHIMMER_OUTPUT:-}" = "eval"; then
    _shimmer_eval_mode=1
  fi
  for _shimmer_arg in "$@"; do
    if test "${_shimmer_arg}" = "--eval"; then
      _shimmer_eval_mode=1
    fi
  done

  # Check if executed directly as a script rather than sourced
  _shimmer_is_sourced=0
  if test -n "${ZSH_VERSION:-}"; then
    case "${ZSH_EVAL_CONTEXT:-}" in
      *:file*) _shimmer_is_sourced=1 ;;
    esac
  elif test -n "${BASH_VERSION:-}"; then
    _shimmer_bash_src="$(eval 'printf "%s" "${BASH_SOURCE[0]:-}"')"
    if test "${_shimmer_caller_zero##*/}" != "${_shimmer_bash_src##*/}"; then
      _shimmer_is_sourced=1
    fi
    unset _shimmer_bash_src
  else
    # Standard POSIX shells (dash, ash, /bin/sh): when executed directly as a script,
    # $0 ends in the script's filename. When sourced via `.`, $0 is the shell executable.
    case "${_shimmer_caller_zero##*/}" in
      load-manifest.sh | *--load-manifest.sh)
        _shimmer_is_sourced=0
        ;;
      *)
        _shimmer_is_sourced=1
        ;;
    esac
  fi
  if test "${_shimmer_is_sourced}" -eq 0 && test "${_shimmer_eval_mode}" -eq 0; then
    # Direct invocation defaults to eval stream output
    _shimmer_eval_mode=1
  fi
}

_shimmer_init_state() {
  _shimmer_manifest_dir="${SHIMMER_MANIFEST_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}/shimmer}"
  _shimmer_manifest_file="${_shimmer_manifest_dir}/manifest.tsv"
  _shimmer_manifest_cksum_file="${_shimmer_manifest_dir}/manifest.cksum"
  _shimmer_columns='#type	real_path	spec_data	link_path'
  _shimmer_binding='#target	'
  _shimmer_snapshot=""
  _shimmer_legacy=0

  _shimmer_mode="${SHIMMER_INTEGRITY_MODE:-warn}"
  case "${SHIMMER_DEBUG_MODE:-}" in
    timed) _shimmer_debug="timed" ;;
    paused) _shimmer_debug="paused" ;;
    *) _shimmer_debug="" ;;
  esac

  _shimmer_has_hires=0
  if test -n "${_shimmer_debug}"; then
    _shimmer_test_date="$(date +%s%N 2>/dev/null || true)"
    case "${_shimmer_test_date}" in
      *[!0-9]* | "") ;;
      *) _shimmer_has_hires=1 ;;
    esac
    unset _shimmer_test_date
  fi

  _shimmer_stat_flag="${SHIMMER_STAT_FLAG:-}"
  _shimmer_stat_fmt="${SHIMMER_STAT_FMT:-}"
  _shimmer_meta=""

  _shimmer_mismatches=""
  _shimmer_updated=""
  _shimmer_skipped=""
  _shimmer_updated_manifest=""
  _shimmer_manifest_changed=0

  _shimmer_t_cksum_start=0
  _shimmer_t_cksum_end=0
  _shimmer_t_load_sum=0

  _shimmer_queue=""
  _shimmer_seen_targets=""
}

_shimmer_gate_auto_update() {
  # Anti-laundering execution gate
  _shimmer_can_update=0
  case "$-" in
    *i*)
      if test -t 0 && test -t 1; then
        _shimmer_can_update=1
      fi
      ;;
  esac
  if test "${SHIMMER_CI:-0}" = "1"; then
    _shimmer_can_update=1
  fi

  if test "${_shimmer_mode}" = "auto-update"; then
    if test "${_shimmer_can_update}" -eq 0; then
      _shimmer_mode="warn"
    else
      _shimmer_is_writable() {
        test -w "$1" || return 1
        if test "$(id -u 2>/dev/null || echo 1)" = "0"; then
          _shimmer_perm="$(stat -c "%a" "$1" 2>/dev/null || stat -f "%OLp" "$1" 2>/dev/null || echo "777")"
          case "${_shimmer_perm}" in
            *[2367]*) return 0 ;;
            *) return 1 ;;
          esac
        fi
        return 0
      }

      if ! _shimmer_is_writable "${_shimmer_manifest_file}" ||
        ! _shimmer_is_writable "${_shimmer_manifest_dir}" ||
        { test "${_shimmer_legacy}" -eq 1 && ! _shimmer_is_writable "${_shimmer_manifest_cksum_file}"; }; then
        _shimmer_mode="warn"
      fi
      unset _shimmer_perm
      unset -f _shimmer_is_writable
    fi
  fi
}

_shimmer_verify_entries() {
  if test -n "${_shimmer_debug}"; then
    _shimmer_t_cksum_start="$(_shimmer_now)"
  fi

  if test -n "${_shimmer_snapshot}"; then
    while IFS='	' read -r _shimmer_type _shimmer_target _shimmer_expected_sig _shimmer_rel; do
      case "${_shimmer_type}" in
        P | B) ;;
        *) continue ;;
      esac

      _shimmer_is_mismatch=0
      _shimmer_curr_sig=""
      _shimmer_display_cksum=""

      _shimmer_missing=0
      if test -f "${_shimmer_target}"; then
        _shimmer_stat_meta "${_shimmer_target}" || true
        if test -n "${_shimmer_meta}"; then
          _shimmer_curr_mtime="${_shimmer_meta%%:*}"
          _shimmer_curr_size="${_shimmer_meta#*:}"
        else
          _shimmer_curr_mtime=""
          _shimmer_curr_size=""
        fi

        _shimmer_exp_mtime="${_shimmer_expected_sig%%:*}"
        _shimmer_rest="${_shimmer_expected_sig#*:}"
        _shimmer_exp_size="${_shimmer_rest%%:*}"
        _shimmer_exp_cksum="${_shimmer_rest#*:}"

        _shimmer_curr_ck=""
        if test -n "${_shimmer_exp_cksum}"; then
          if _shimmer_curr_ck="$(cksum <"${_shimmer_target}")"; then
            _shimmer_curr_ck="${_shimmer_curr_ck%% *}"
          fi
          if test "${_shimmer_curr_ck}" != "${_shimmer_exp_cksum}"; then
            _shimmer_is_mismatch=1
          fi
        elif test "${_shimmer_curr_mtime}" != "${_shimmer_exp_mtime}" ||
          test "${_shimmer_curr_size}" != "${_shimmer_exp_size}"; then
          _shimmer_is_mismatch=1
        fi

        _shimmer_curr_sig="${_shimmer_curr_mtime}:${_shimmer_curr_size}:${_shimmer_curr_ck}"
        _shimmer_display_cksum="${_shimmer_curr_ck:-${_shimmer_curr_mtime}}"
      else
        _shimmer_missing=1
        _shimmer_is_mismatch=1
        _shimmer_display_cksum="missing"
      fi

      if test "${_shimmer_is_mismatch}" -eq 1; then
        if test "${_shimmer_mode}" = "halt"; then
          printf 'shimmer: Integrity mismatch on %s (expected %s, got %s). Halting session.\n' \
            "${_shimmer_rel}" "${_shimmer_expected_sig}" "${_shimmer_curr_sig:-missing}" >&2
          if test "${_shimmer_eval_mode}" -eq 1; then
            printf 'return 1 2>/dev/null || exit 1\n'
          fi
          return 1
        elif test "${_shimmer_missing}" -eq 1; then
          _shimmer_mismatches="${_shimmer_mismatches}  - ${_shimmer_rel} (missing: skipped)
"
        elif test "${_shimmer_mode}" = "auto-update" &&
          test -n "${_shimmer_meta}" &&
          { test -z "${_shimmer_exp_cksum}" || test -n "${_shimmer_curr_ck}"; }; then
          _shimmer_updated="${_shimmer_updated}  - ${_shimmer_rel} (updated signature: ${_shimmer_curr_sig})
"
          _shimmer_expected_sig="${_shimmer_curr_sig}"
          _shimmer_manifest_changed=1
        elif test "${_shimmer_mode}" = "skip"; then
          _shimmer_skipped="${_shimmer_skipped}  - ${_shimmer_rel} (signature mismatch: skipped)
"
        else
          _shimmer_mismatches="${_shimmer_mismatches}  - ${_shimmer_rel} (checksum changed)
"
        fi
      fi

      _shimmer_updated_manifest="${_shimmer_updated_manifest}${_shimmer_type}	${_shimmer_target}	${_shimmer_expected_sig}	${_shimmer_rel}
"

      if test "${_shimmer_type}" = "P" && test "${_shimmer_missing}" -eq 0; then
        if test "${_shimmer_mode}" = "skip" && test "${_shimmer_is_mismatch}" -eq 1; then
          :
        else
          _shimmer_queue="${_shimmer_queue}${_shimmer_rel}	${_shimmer_target}	${_shimmer_display_cksum}
"
        fi
      fi
    done <"${_shimmer_snapshot}"
  fi

  if test "${_shimmer_manifest_changed}" -eq 1 && ! _shimmer_publish; then
    printf 'shimmer: Integrity mismatch detected; could not publish manifest update (busy, changed, or unwritable): %s\n' "${_shimmer_manifest_file}" >&2
    _shimmer_updated=""
  fi
  _shimmer_clear_snapshot

  if test -n "${_shimmer_debug}"; then
    _shimmer_t_cksum_end="$(_shimmer_now)"
  fi
  return 0
}

_shimmer_emit_eval_entry() {
  # Output in eval stream mode
  _shimmer_bname="${_shimmer_rel##*/}"

  # Capture PATH at execution time, after earlier profiles may change it.
  printf '_shimmer_pre_hook_path="${PATH}"\n'
  if test -n "${SHIMMER_PROFILE_PRE_COMMAND:-}"; then
    printf '( SHIMMER_HOOK_SCRIPT=%s SHIMMER_HOOK_TARGET=%s SHIMMER_PRE_PATH="${_shimmer_pre_hook_path}"; export SHIMMER_HOOK_SCRIPT SHIMMER_HOOK_TARGET SHIMMER_PRE_PATH; eval %s )\n' \
      "$(_shimmer_quote_word "${_shimmer_bname}")" \
      "$(_shimmer_quote_word "${_shimmer_target}")" \
      "$(_shimmer_quote_word "${SHIMMER_PROFILE_PRE_COMMAND}")"
  fi

  printf '. %s\n' "$(_shimmer_quote_word "${_shimmer_target}")"

  if test -n "${SHIMMER_PROFILE_POST_COMMAND:-}"; then
    printf '_shimmer_status=$?; ( SHIMMER_HOOK_SCRIPT=%s SHIMMER_HOOK_TARGET=%s SHIMMER_HOOK_STATUS="${_shimmer_status}" SHIMMER_PRE_PATH="${_shimmer_pre_hook_path}"; export SHIMMER_HOOK_SCRIPT SHIMMER_HOOK_TARGET SHIMMER_HOOK_STATUS SHIMMER_PRE_PATH; eval %s ); unset _shimmer_status\n' \
      "$(_shimmer_quote_word "${_shimmer_bname}")" \
      "$(_shimmer_quote_word "${_shimmer_target}")" \
      "$(_shimmer_quote_word "${SHIMMER_PROFILE_POST_COMMAND}")"
  fi
  printf 'unset _shimmer_pre_hook_path\n'
}

_shimmer_source_entry() {
  # Direct sourced execution
  _shimmer_bname="${_shimmer_rel##*/}"

  if test -n "${SHIMMER_PROFILE_PRE_COMMAND:-}"; then
    (
      SHIMMER_HOOK_SCRIPT="${_shimmer_bname}"
      SHIMMER_HOOK_TARGET="${_shimmer_target}"
      SHIMMER_PRE_PATH="${PATH}"
      export SHIMMER_HOOK_SCRIPT SHIMMER_HOOK_TARGET SHIMMER_PRE_PATH
      eval "${SHIMMER_PROFILE_PRE_COMMAND}"
    )
  fi

  _shimmer_pre_hook_path="${PATH}"

  if test -n "${_shimmer_debug}"; then
    if test "${_shimmer_debug}" = "paused"; then
      printf 'continue paused? [Y] ' >&2
      if test -r /dev/tty && test -t 1; then
        read -r _shimmer_paused_resp </dev/tty || _shimmer_paused_resp="n"
      else
        read -r _shimmer_paused_resp <&3 || _shimmer_paused_resp="n"
      fi
      case "${_shimmer_paused_resp}" in
        "" | [Yy] | [Yy][Ee][Ss]) ;;
        *) return 1 ;;
      esac
    fi

    _shimmer_t0="$(_shimmer_now)"
    # shellcheck disable=SC1090 # Target path is resolved dynamically from the verified manifest.
    . "${_shimmer_target}"
    _shimmer_target_status=$?
    _shimmer_t1="$(_shimmer_now)"
    _shimmer_dur="$(_shimmer_diff "${_shimmer_t0}" "${_shimmer_t1}")"
    _shimmer_t_load_sum=$((_shimmer_t_load_sum + (_shimmer_t1 - _shimmer_t0)))
    _shimmer_abbrev_cksum="${_shimmer_display_cksum:-000000}"
    if test "${#_shimmer_abbrev_cksum}" -gt 7; then
      _shimmer_abbrev_cksum="$(printf '%.7s' "${_shimmer_abbrev_cksum}")"
    fi
    printf '[%s] [%s] %s\n' "${_shimmer_dur}" "${_shimmer_abbrev_cksum}" "${_shimmer_rel}"
  else
    # shellcheck disable=SC1090 # Target path is resolved dynamically from the verified manifest.
    . "${_shimmer_target}"
    _shimmer_target_status=$?
  fi

  if test -n "${SHIMMER_PROFILE_POST_COMMAND:-}"; then
    (
      SHIMMER_HOOK_SCRIPT="${_shimmer_bname}"
      SHIMMER_HOOK_TARGET="${_shimmer_target}"
      SHIMMER_HOOK_STATUS="${_shimmer_target_status}"
      SHIMMER_PRE_PATH="${_shimmer_pre_hook_path}"
      export SHIMMER_HOOK_SCRIPT SHIMMER_HOOK_TARGET SHIMMER_HOOK_STATUS SHIMMER_PRE_PATH
      eval "${SHIMMER_PROFILE_POST_COMMAND}"
    )
  fi
  return 0
}

_shimmer_process_queue() {
  # Sort verified profile scripts using sort -Vf on link_path (_shimmer_rel)
  test -n "${_shimmer_queue}" || return 0
  if printf 'a\n' | sort -V >/dev/null 2>&1; then
    _shimmer_sorted_queue="$(printf '%s' "${_shimmer_queue}" | sort -Vf -t'	' -k1,1)"
  else
    _shimmer_sorted_queue="$(printf '%s' "${_shimmer_queue}" | sort -f -t'	' -k1,1)"
  fi

  while IFS='	' read -r _shimmer_rel _shimmer_target _shimmer_display_cksum; do
    test -n "${_shimmer_rel}" || continue
    case "
${_shimmer_seen_targets}
" in
      *"
${_shimmer_target}
"*)
        continue
        ;;
    esac
    _shimmer_seen_targets="${_shimmer_seen_targets}${_shimmer_target}
"

    if test "${_shimmer_eval_mode}" -eq 1; then
      _shimmer_emit_eval_entry
    else
      _shimmer_source_entry || return 1
    fi
  done 3<&0 <<EOF
${_shimmer_sorted_queue}
EOF
  return 0
}

_shimmer_emit_summary() {
  if test -n "${_shimmer_debug}"; then
    _shimmer_cksum_dur="$(_shimmer_diff "${_shimmer_t_cksum_start}" "${_shimmer_t_cksum_end}")"
    _shimmer_load_dur="$(_shimmer_diff 0 "${_shimmer_t_load_sum}")"
    _shimmer_total_ns=$(((_shimmer_t_cksum_end - _shimmer_t_cksum_start) + _shimmer_t_load_sum))
    _shimmer_total_dur="$(_shimmer_diff 0 "${_shimmer_total_ns}")"
    printf '[%s cksum] [%s load] [%s total]\n' "${_shimmer_cksum_dur}" "${_shimmer_load_dur}" "${_shimmer_total_dur}"
  fi

  if test -n "${_shimmer_updated}"; then
    printf 'shimmer: Integrity mismatch detected and updated:\n%s' "${_shimmer_updated}" >&2
  fi
  if test -n "${_shimmer_skipped}"; then
    printf 'shimmer: Integrity mismatch detected; skipped loading:\n%sRun `shimmer cksum` or investigate source changes.\n' "${_shimmer_skipped}" >&2
  elif test -n "${_shimmer_mismatches}"; then
    printf 'shimmer: Integrity mismatch detected:\n%sPotential need for research or re-checksumming (run `shimmer cksum`).\n' "${_shimmer_mismatches}" >&2
  fi
}

_shimmer_run() {
  _shimmer_detect_invocation "$@"
  _shimmer_init_state

  if test -f "${_shimmer_manifest_file}" && ! _shimmer_capture; then
    printf 'shimmer: CRITICAL INTEGRITY TAMPER on %s! Invalid manifest snapshot; halting session startup.\n' "${_shimmer_manifest_file}" >&2
    if test "${_shimmer_eval_mode}" -eq 1; then
      printf 'return 1 2>/dev/null || exit 1\n'
    fi
    return 1
  fi

  _shimmer_gate_auto_update
  _shimmer_verify_entries || return 1
  _shimmer_process_queue || return 1
  _shimmer_emit_summary
  return 0
}

_shimmer_teardown() {
  if test -n "${_shimmer_snapshot:-}"; then
    rm -f "${_shimmer_snapshot}"
  fi
  unset _shimmer_snapshot _shimmer_columns _shimmer_binding _shimmer_legacy
  unset _shimmer_header _shimmer_unused _shimmer_payload_header
  unset _shimmer_manifest_dir _shimmer_manifest_file _shimmer_manifest_cksum_file
  unset _shimmer_mode _shimmer_debug _shimmer_can_update _shimmer_has_hires
  unset _shimmer_stat_flag _shimmer_stat_fmt _shimmer_sm_file _shimmer_sm_out
  unset _shimmer_mismatches _shimmer_updated _shimmer_skipped _shimmer_updated_manifest _shimmer_manifest_changed
  unset _shimmer_t_cksum_start _shimmer_t_cksum_end _shimmer_t_load_sum _shimmer_cksum_dur _shimmer_load_dur _shimmer_total_ns _shimmer_total_dur
  unset _shimmer_caller_zero _shimmer_eval_mode _shimmer_queue _shimmer_seen_targets _shimmer_is_sourced _shimmer_arg _shimmer_sorted_queue _shimmer_bname _shimmer_pre_hook_path _shimmer_target_status
  unset _shimmer_expected_manifest_cksum _shimmer_actual_manifest_cksum
  unset _shimmer_type _shimmer_target _shimmer_expected_sig _shimmer_rel _shimmer_is_mismatch _shimmer_curr_sig _shimmer_display_cksum
  unset _shimmer_meta _shimmer_curr_mtime _shimmer_curr_size _shimmer_exp_mtime _shimmer_rest _shimmer_exp_size _shimmer_exp_cksum _shimmer_curr_ck
  unset _shimmer_t0 _shimmer_t1 _shimmer_dur _shimmer_abbrev_cksum _shimmer_paused_resp
  unset _shimmer_missing _shimmer_perm _shimmer_test_date
  unset _shimmer_bash_src _shimmer_ck _shimmer_lock _shimmer_payload _shimmer_status _shimmer_tmp _shimmer_word
  for _shimmer_fn in \
    _shimmer_capture _shimmer_publish _shimmer_clear_snapshot _shimmer_is_writable \
    _shimmer_now _shimmer_diff _shimmer_stat_meta _shimmer_quote_word \
    _shimmer_detect_invocation _shimmer_init_state _shimmer_gate_auto_update \
    _shimmer_verify_entries _shimmer_emit_eval_entry _shimmer_source_entry \
    _shimmer_process_queue _shimmer_emit_summary _shimmer_run; do
    unset -f "${_shimmer_fn}" 2>/dev/null || true
  done
  unset _shimmer_fn
  unset -f _shimmer_teardown 2>/dev/null || true
}

_shimmer_rc=0
if _shimmer_run "$0" "$@"; then
  _shimmer_rc=0
else
  _shimmer_rc=$?
fi
_shimmer_teardown
if test "${_shimmer_rc}" -ne 0; then
  unset _shimmer_rc
  return 1 2>/dev/null || exit 1
fi
unset _shimmer_rc
