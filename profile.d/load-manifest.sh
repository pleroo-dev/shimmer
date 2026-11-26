#!/usr/bin/env sh
# shellcheck disable=SC2016,SC2317
# Shimmer session manifest loader
# Sourced in shell startup to validate and load package profile scripts

_shimmer_eval_mode=0
if test "${SHIMMER_OUTPUT:-}" = "eval"; then
  _shimmer_eval_mode=1
fi
for _arg in "$@"; do
  if test "${_arg}" = "--eval"; then
    _shimmer_eval_mode=1
  fi
done
# Check if executed directly as a script rather than sourced
_is_sourced=0
if test -n "${ZSH_VERSION:-}"; then
  case "${ZSH_EVAL_CONTEXT:-}" in
    *:file*) _is_sourced=1 ;;
  esac
elif test -n "${BASH_VERSION:-}"; then
  _bash_src="$(eval 'printf "%s" "${BASH_SOURCE[0]:-}"')"
  if test "${0##*/}" != "${_bash_src##*/}"; then
    _is_sourced=1
  fi
  unset _bash_src
fi
if test "${_is_sourced}" -eq 0 && test "${_shimmer_eval_mode}" -eq 0; then
  # Direct invocation defaults to eval stream output
  _shimmer_eval_mode=1
fi

_shimmer_manifest_dir="${SHIMMER_MANIFEST_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}/shimmer}"
_shimmer_manifest_file="${_shimmer_manifest_dir}/manifest.tsv"
_shimmer_manifest_cksum_file="${_shimmer_manifest_dir}/manifest.cksum"
if test ! -f "${_shimmer_manifest_cksum_file}" && test -f "${_shimmer_manifest_dir}/manifest.hash"; then
  _shimmer_manifest_cksum_file="${_shimmer_manifest_dir}/manifest.hash"
fi

# Step 0: Manifest integrity check
if test -f "${_shimmer_manifest_file}"; then
  if test ! -f "${_shimmer_manifest_cksum_file}"; then
    printf 'shimmer: CRITICAL INTEGRITY TAMPER on %s!\n' "${_shimmer_manifest_file}" >&2
    printf '  Manifest cksum sidecar %s is missing. Halting session startup.\n' "${_shimmer_manifest_cksum_file}" >&2
    if test "${_shimmer_eval_mode}" -eq 1; then
      printf 'return 1 2>/dev/null || exit 1\n'
    fi
    return 1 2>/dev/null || exit 1
  fi

  read -r _expected_manifest_cksum _ <"${_shimmer_manifest_cksum_file}" 2>/dev/null || _expected_manifest_cksum=""
  _actual_manifest_cksum="$(cksum "${_shimmer_manifest_file}" 2>/dev/null)"
  _actual_manifest_cksum="${_actual_manifest_cksum%% *}"

  if test "${_actual_manifest_cksum}" != "${_expected_manifest_cksum}"; then
    printf 'shimmer: CRITICAL INTEGRITY TAMPER on %s!\n' "${_shimmer_manifest_file}" >&2
    printf '  Manifest data has been modified. Halting session startup.\n' >&2
    if test "${_shimmer_eval_mode}" -eq 1; then
      printf 'return 1 2>/dev/null || exit 1\n'
    fi
    return 1 2>/dev/null || exit 1
  fi
fi

_shimmer_mode="${SHIMMER_INTEGRITY_MODE:-warn}"
_shimmer_raw_debug="${SHIMMER_DEBUG_MODE:-}"
case "${_shimmer_raw_debug}" in
  timed | time) _shimmer_debug="timed" ;;
  paused | pause | stutter) _shimmer_debug="paused" ;;
  *) _shimmer_debug="${_shimmer_raw_debug}" ;;
esac
unset _shimmer_raw_debug
_shimmer_max_cksum="${SHIMMER_MAX_CKSUM:-${SHIMMER_MAX_HASH:-1048576}}"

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

if test "${_shimmer_mode}" = "auto-update" && test "${_shimmer_can_update}" -eq 0; then
  _shimmer_mode="warn"
fi

_shimmer_has_hires=0
if test -n "${_shimmer_debug}"; then
  _shimmer_test_date="$(date +%s%N 2>/dev/null || true)"
  case "${_shimmer_test_date}" in
    *[!0-9]* | "") ;;
    *) _shimmer_has_hires=1 ;;
  esac
  unset _shimmer_test_date
fi

_shimmer_stat_flag="-c"
_shimmer_stat_fmt='%Y:%s'
if ! stat -c '%Y:%s' / >/dev/null 2>&1; then
  _shimmer_stat_flag="-f"
  _shimmer_stat_fmt='%m:%z'
fi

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

_shimmer_mismatches=""
_shimmer_updated=""
_shimmer_skipped=""
_shimmer_updated_manifest=""
_shimmer_manifest_changed=0

# Timing telemetry tracking
_shimmer_t_cksum_start=0
_shimmer_t_cksum_end=0
_shimmer_t_load_sum=0
if test -n "${_shimmer_debug}"; then
  _shimmer_t_cksum_start="$(_shimmer_now)"
fi

# Sourcing queue for verified scripts
_shimmer_queue=""

if test -f "${_shimmer_manifest_file}"; then
  while IFS='	' read -r _type _target _expected_sig _rel <&3; do
    case "${_type}" in
      P | B) ;;
      *) continue ;;
    esac

    _is_mismatch=0
    _curr_sig=""
    _display_cksum=""

    if test -f "${_target}"; then
      _meta="$(stat "${_shimmer_stat_flag}" "${_shimmer_stat_fmt}" "${_target}" 2>/dev/null || true)"
      _curr_mtime="${_meta%%:*}"
      _curr_size="${_meta#*:}"

      _exp_mtime="${_expected_sig%%:*}"
      _rest="${_expected_sig#*:}"
      _exp_size="${_rest%%:*}"
      _exp_cksum="${_rest#*:}"

      _curr_ck=""
      if test -n "${_exp_cksum}"; then
        if test "${_curr_mtime}" != "${_exp_mtime}" || test "${_curr_size}" != "${_exp_size}"; then
          _curr_ck="$(cksum "${_target}" 2>/dev/null)"
          _curr_ck="${_curr_ck%% *}"
          if test "${_curr_ck}" != "${_exp_cksum}"; then
            _is_mismatch=1
          fi
        else
          _curr_ck="${_exp_cksum}"
        fi
      else
        if test "${_curr_mtime}" != "${_exp_mtime}" || test "${_curr_size}" != "${_exp_size}"; then
          _is_mismatch=1
          if test -n "${_curr_size}" && test "${_curr_size}" -le "${_shimmer_max_cksum:-1048576}" 2>/dev/null; then
            _curr_ck="$(cksum "${_target}" 2>/dev/null)"
            _curr_ck="${_curr_ck%% *}"
          fi
        fi
      fi

      _curr_sig="${_curr_mtime}:${_curr_size}:${_curr_ck}"
      _display_cksum="${_curr_ck:-${_curr_mtime}}"
    else
      _is_mismatch=1
      _display_cksum="missing"
    fi

    if test "${_is_mismatch}" -eq 1; then
      if test "${_shimmer_mode}" = "halt"; then
        printf 'shimmer: Integrity mismatch on %s (expected %s, got %s). Halting session.\n' \
          "${_rel}" "${_expected_sig}" "${_curr_sig:-missing}" >&2
        exec 3<&-
        if test "${_shimmer_eval_mode}" -eq 1; then
          printf 'return 1 2>/dev/null || exit 1\n'
        fi
        # Teardown internal state
        unset _shimmer_manifest_dir _shimmer_manifest_file _shimmer_manifest_cksum_file
        unset _shimmer_mode _shimmer_debug _shimmer_max_cksum _shimmer_can_update _shimmer_has_hires
        unset _shimmer_stat_flag _shimmer_stat_fmt
        unset _shimmer_mismatches _shimmer_updated _shimmer_skipped _shimmer_updated_manifest _shimmer_manifest_changed
        unset _shimmer_eval_mode _shimmer_queue _is_sourced _arg
        unset _expected_manifest_cksum _actual_manifest_cksum
        unset _type _target _expected_sig _rel _is_mismatch _curr_sig _display_cksum
        unset _meta _curr_mtime _curr_size _exp_mtime _rest _exp_size _exp_cksum _curr_ck
        unset _t0 _t1 _dur _abbrev_cksum _paused_resp _stutter_resp
        unset -f _shimmer_now _shimmer_diff
        return 1 2>/dev/null || exit 1
      elif test "${_shimmer_mode}" = "auto-update"; then
        _shimmer_updated="${_shimmer_updated}  - ${_rel} (updated signature: ${_curr_sig})\n"
        _expected_sig="${_curr_sig}"
        _shimmer_manifest_changed=1
      elif test "${_shimmer_mode}" = "skip"; then
        _shimmer_skipped="${_shimmer_skipped}  - ${_rel} (signature mismatch: skipped)\n"
      else
        _shimmer_mismatches="${_shimmer_mismatches}  - ${_rel} (checksum changed)\n"
      fi
    fi

    _shimmer_updated_manifest="${_shimmer_updated_manifest}${_type}	${_target}	${_expected_sig}	${_rel}
"

    if test "${_type}" = "P"; then
      if test "${_shimmer_mode}" = "skip" && test "${_is_mismatch}" -eq 1; then
        :
      else
        _shimmer_queue="${_shimmer_queue}${_rel}	${_target}	${_display_cksum}
"
      fi
    fi
  done 3<"${_shimmer_manifest_file}"
fi

if test -n "${_shimmer_debug}"; then
  _shimmer_t_cksum_end="$(_shimmer_now)"
fi

# Sort verified profile scripts using sort -Vf on link_path (_rel)
if test -n "${_shimmer_queue}"; then
  # Check if sort supports -V
  _sort_args="-Vf"
  if ! printf 'a\n' | sort -V >/dev/null 2>&1; then
    _sort_args="-f"
  fi

  _sorted_queue="$(printf '%s' "${_shimmer_queue}" | sort ${_sort_args} -k1,1)"

  while IFS='	' read -r _rel _target _display_cksum; do
    test -n "${_rel}" || continue

    if test "${_shimmer_eval_mode}" -eq 1; then
      # Output in eval stream mode
      _bname="${_rel##*/}"

      # Emit pre-hook if configured
      if test -n "${SHIMMER_PROFILE_PRE_COMMAND:-}"; then
        printf '( SHIMMER_HOOK_SCRIPT="%s" SHIMMER_HOOK_TARGET="%s" SHIMMER_PRE_PATH="%s"; export SHIMMER_HOOK_SCRIPT SHIMMER_HOOK_TARGET SHIMMER_PRE_PATH; eval "%s" )\n' \
          "${_bname}" \
          "${_target}" \
          "${PATH}" \
          "${SHIMMER_PROFILE_PRE_COMMAND}"
      fi

      # Emit script sourcing
      printf '. "%s"\n' "${_target}"

      # Emit post-hook if configured
      if test -n "${SHIMMER_PROFILE_POST_COMMAND:-}"; then
        printf '_shimmer_status=$?; ( SHIMMER_HOOK_SCRIPT="%s" SHIMMER_HOOK_TARGET="%s" SHIMMER_HOOK_STATUS="${_shimmer_status}" SHIMMER_PRE_PATH="%s"; export SHIMMER_HOOK_SCRIPT SHIMMER_HOOK_TARGET SHIMMER_HOOK_STATUS SHIMMER_PRE_PATH; eval "%s" ); unset _shimmer_status\n' \
          "${_bname}" \
          "${_target}" \
          "${PATH}" \
          "${SHIMMER_PROFILE_POST_COMMAND}"
      fi
    else
      # Direct sourced execution
      _bname="${_rel##*/}"

      if test -n "${SHIMMER_PROFILE_PRE_COMMAND:-}"; then
        (
          SHIMMER_HOOK_SCRIPT="${_bname}"
          SHIMMER_HOOK_TARGET="${_target}"
          SHIMMER_PRE_PATH="${PATH}"
          export SHIMMER_HOOK_SCRIPT SHIMMER_HOOK_TARGET SHIMMER_PRE_PATH
          eval "${SHIMMER_PROFILE_PRE_COMMAND}"
        )
      fi

      _pre_hook_path="${PATH}"

      if test -n "${_shimmer_debug}"; then
        if test "${_shimmer_debug}" = "paused"; then
          printf 'continue paused? [Y] ' >&2
          if test -r /dev/tty && test -t 1; then
            read -r _paused_resp </dev/tty || _paused_resp="n"
          else
            read -r _paused_resp || _paused_resp="n"
          fi
          case "${_paused_resp}" in
            "" | [Yy] | [Yy][Ee][Ss]) ;;
            *)
              unset -f _shimmer_now _shimmer_diff
              return 1 2>/dev/null || exit 1
              ;;
          esac
        fi

        _t0="$(_shimmer_now)"
        # shellcheck disable=SC1090
        . "${_target}"
        _target_status=$?
        _t1="$(_shimmer_now)"
        _dur="$(_shimmer_diff "${_t0}" "${_t1}")"
        _shimmer_t_load_sum=$((_shimmer_t_load_sum + (_t1 - _t0)))
        _abbrev_cksum="${_display_cksum:-000000}"
        if test "${#_abbrev_cksum}" -gt 7; then
          _abbrev_cksum="$(printf '%.7s' "${_abbrev_cksum}")"
        fi
        printf '[%s] [%s] %s\n' "${_dur}" "${_abbrev_cksum}" "${_rel}"
      else
        # shellcheck disable=SC1090
        . "${_target}"
        _target_status=$?
      fi

      if test -n "${SHIMMER_PROFILE_POST_COMMAND:-}"; then
        (
          SHIMMER_HOOK_SCRIPT="${_bname}"
          SHIMMER_HOOK_TARGET="${_target}"
          SHIMMER_HOOK_STATUS="${_target_status}"
          SHIMMER_PRE_PATH="${_pre_hook_path}"
          export SHIMMER_HOOK_SCRIPT SHIMMER_HOOK_TARGET SHIMMER_HOOK_STATUS SHIMMER_PRE_PATH
          eval "${SHIMMER_PROFILE_POST_COMMAND}"
        )
      fi
    fi
  done <<EOF
${_sorted_queue}
EOF
fi

if test -n "${_shimmer_debug}"; then
  _shimmer_cksum_dur="$(_shimmer_diff "${_shimmer_t_cksum_start}" "${_shimmer_t_cksum_end}")"
  _shimmer_load_dur="$(_shimmer_diff 0 "${_shimmer_t_load_sum}")"
  _shimmer_total_ns=$(((_shimmer_t_cksum_end - _shimmer_t_cksum_start) + _shimmer_t_load_sum))
  _shimmer_total_dur="$(_shimmer_diff 0 "${_shimmer_total_ns}")"
  printf '[%s cksum] [%s load] [%s total]\n' "${_shimmer_cksum_dur}" "${_shimmer_load_dur}" "${_shimmer_total_dur}"
fi

if test "${_shimmer_manifest_changed}" -eq 1 && test -w "${_shimmer_manifest_file}"; then
  # Keep column header if was present
  if ! printf '%s' "${_shimmer_updated_manifest}" | grep -q '^#'; then
    _shimmer_updated_manifest="#type	real_path	spec_data	link_path
${_shimmer_updated_manifest}"
  fi
  printf '%s' "${_shimmer_updated_manifest}" >"${_shimmer_manifest_file}"
  _new_cksum="$(cksum "${_shimmer_manifest_file}" 2>/dev/null)"
  printf '%s\n' "${_new_cksum%% *}" >"${_shimmer_manifest_cksum_file}"
fi

if test -n "${_shimmer_updated}"; then
  printf 'shimmer: Integrity mismatch detected and updated:\n%b' "${_shimmer_updated}" >&2
elif test -n "${_shimmer_skipped}"; then
  printf 'shimmer: Integrity mismatch detected; skipped loading:\n%bRun `shimmer --mode=cksum` or investigate source changes.\n' "${_shimmer_skipped}" >&2
elif test -n "${_shimmer_mismatches}"; then
  printf 'shimmer: Integrity mismatch detected:\n%bPotential need for research or re-cksumming (run `shimmer --mode=cksum`).\n' "${_shimmer_mismatches}" >&2
fi

# Clean session teardown
unset _shimmer_manifest_dir _shimmer_manifest_file _shimmer_manifest_cksum_file
unset _shimmer_mode _shimmer_debug _shimmer_max_cksum _shimmer_can_update _shimmer_has_hires
unset _shimmer_stat_flag _shimmer_stat_fmt
unset _shimmer_mismatches _shimmer_updated _shimmer_skipped _shimmer_updated_manifest _shimmer_manifest_changed
unset _shimmer_t_cksum_start _shimmer_t_cksum_end _shimmer_t_load_sum _shimmer_cksum_dur _shimmer_load_dur _shimmer_total_ns _shimmer_total_dur
unset _shimmer_eval_mode _shimmer_queue _is_sourced _arg _sorted_queue _sort_args _bname _pre_hook_path _target_status
unset _expected_manifest_cksum _actual_manifest_cksum
unset _type _target _expected_sig _rel _is_mismatch _curr_sig _display_cksum
unset _meta _curr_mtime _curr_size _exp_mtime _rest _exp_size _exp_cksum _curr_ck
unset _t0 _t1 _dur _abbrev_cksum _paused_resp _stutter_resp
unset -f _shimmer_now _shimmer_diff
