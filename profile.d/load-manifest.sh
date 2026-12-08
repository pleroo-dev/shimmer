#!/usr/bin/env sh
# shellcheck disable=SC2016,SC2317
# Shimmer session manifest loader
# Sourced in shell startup to validate and load package profile scripts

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
  if test "${0##*/}" != "${_shimmer_bash_src##*/}"; then
    _shimmer_is_sourced=1
  fi
  unset _shimmer_bash_src
else
  # Standard POSIX shells (dash, ash, /bin/sh): when executed directly as a script,
  # $0 ends in the script's filename. When sourced via `.`, $0 is the shell executable.
  case "${0##*/}" in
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

  read -r _shimmer_expected_manifest_cksum _ <"${_shimmer_manifest_cksum_file}" 2>/dev/null || _shimmer_expected_manifest_cksum=""
  _shimmer_actual_manifest_cksum="$(cksum "${_shimmer_manifest_file}" 2>/dev/null)"
  _shimmer_actual_manifest_cksum="${_shimmer_actual_manifest_cksum%% *}"

  if test "${_shimmer_actual_manifest_cksum}" != "${_shimmer_expected_manifest_cksum}"; then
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
  timed) _shimmer_debug="timed" ;;
  paused) _shimmer_debug="paused" ;;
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

    _shimmer_can_write_cksum=0
    if test -f "${_shimmer_manifest_cksum_file}"; then
      _shimmer_is_writable "${_shimmer_manifest_cksum_file}" && _shimmer_can_write_cksum=1
    elif test -d "${_shimmer_manifest_dir}"; then
      _shimmer_is_writable "${_shimmer_manifest_dir}" && _shimmer_can_write_cksum=1
    fi

    if ! _shimmer_is_writable "${_shimmer_manifest_file}" || test "${_shimmer_can_write_cksum}" -eq 0; then
      _shimmer_mode="warn"
    fi
    unset _shimmer_perm _shimmer_can_write_cksum
    unset -f _shimmer_is_writable
  fi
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

_shimmer_stat_flag="${SHIMMER_STAT_FLAG:-}"
_shimmer_stat_fmt="${SHIMMER_STAT_FMT:-}"
_shimmer_meta=""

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
_shimmer_seen_targets=""

if test -f "${_shimmer_manifest_file}"; then
  while IFS='	' read -r _shimmer_type _shimmer_target _shimmer_expected_sig _shimmer_rel <&3; do
    case "${_shimmer_type}" in
      P | B) ;;
      *) continue ;;
    esac

    _shimmer_is_mismatch=0
    _shimmer_curr_sig=""
    _shimmer_display_cksum=""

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
        if test "${_shimmer_curr_mtime}" != "${_shimmer_exp_mtime}" || test "${_shimmer_curr_size}" != "${_shimmer_exp_size}"; then
          _shimmer_curr_ck="$(cksum "${_shimmer_target}" 2>/dev/null)"
          _shimmer_curr_ck="${_shimmer_curr_ck%% *}"
          if test "${_shimmer_curr_ck}" != "${_shimmer_exp_cksum}"; then
            _shimmer_is_mismatch=1
          fi
        else
          _shimmer_curr_ck="${_shimmer_exp_cksum}"
        fi
      else
        if test "${_shimmer_curr_mtime}" != "${_shimmer_exp_mtime}" || test "${_shimmer_curr_size}" != "${_shimmer_exp_size}"; then
          _shimmer_is_mismatch=1
          if test -n "${_shimmer_curr_size}" && test "${_shimmer_curr_size}" -le "${_shimmer_max_cksum:-1048576}" 2>/dev/null; then
            _shimmer_curr_ck="$(cksum "${_shimmer_target}" 2>/dev/null)"
            _shimmer_curr_ck="${_shimmer_curr_ck%% *}"
          fi
        fi
      fi

      _shimmer_curr_sig="${_shimmer_curr_mtime}:${_shimmer_curr_size}:${_shimmer_curr_ck}"
      _shimmer_display_cksum="${_shimmer_curr_ck:-${_shimmer_curr_mtime}}"
    else
      _shimmer_is_mismatch=1
      _shimmer_display_cksum="missing"
    fi

    if test "${_shimmer_is_mismatch}" -eq 1; then
      if test "${_shimmer_mode}" = "halt"; then
        printf 'shimmer: Integrity mismatch on %s (expected %s, got %s). Halting session.\n' \
          "${_shimmer_rel}" "${_shimmer_expected_sig}" "${_shimmer_curr_sig:-missing}" >&2
        exec 3<&-
        if test "${_shimmer_eval_mode}" -eq 1; then
          printf 'return 1 2>/dev/null || exit 1\n'
        fi
        # Teardown internal state
        unset _shimmer_manifest_dir _shimmer_manifest_file _shimmer_manifest_cksum_file
        unset _shimmer_mode _shimmer_debug _shimmer_max_cksum _shimmer_can_update _shimmer_has_hires
        unset _shimmer_stat_flag _shimmer_stat_fmt _shimmer_sm_file _shimmer_sm_out
        unset _shimmer_mismatches _shimmer_updated _shimmer_skipped _shimmer_updated_manifest _shimmer_manifest_changed
        unset _shimmer_eval_mode _shimmer_queue _shimmer_seen_targets _shimmer_is_sourced _shimmer_arg
        unset _shimmer_expected_manifest_cksum _shimmer_actual_manifest_cksum
        unset _shimmer_type _shimmer_target _shimmer_expected_sig _shimmer_rel _shimmer_is_mismatch _shimmer_curr_sig _shimmer_display_cksum
        unset _shimmer_meta _shimmer_curr_mtime _shimmer_curr_size _shimmer_exp_mtime _shimmer_rest _shimmer_exp_size _shimmer_exp_cksum _shimmer_curr_ck
        unset _shimmer_t0 _shimmer_t1 _shimmer_dur _shimmer_abbrev_cksum _shimmer_paused_resp
        unset -f _shimmer_now _shimmer_diff _shimmer_stat_meta
        return 1 2>/dev/null || exit 1
      elif test "${_shimmer_mode}" = "auto-update"; then
        _shimmer_updated="${_shimmer_updated}  - ${_shimmer_rel} (updated signature: ${_shimmer_curr_sig})\n"
        _shimmer_expected_sig="${_shimmer_curr_sig}"
        _shimmer_manifest_changed=1
      elif test "${_shimmer_mode}" = "skip"; then
        _shimmer_skipped="${_shimmer_skipped}  - ${_shimmer_rel} (signature mismatch: skipped)\n"
      else
        _shimmer_mismatches="${_shimmer_mismatches}  - ${_shimmer_rel} (checksum changed)\n"
      fi
    fi

    _shimmer_updated_manifest="${_shimmer_updated_manifest}${_shimmer_type}	${_shimmer_target}	${_shimmer_expected_sig}	${_shimmer_rel}
"

    if test "${_shimmer_type}" = "P"; then
      if test "${_shimmer_mode}" = "skip" && test "${_shimmer_is_mismatch}" -eq 1; then
        :
      else
        _shimmer_queue="${_shimmer_queue}${_shimmer_rel}	${_shimmer_target}	${_shimmer_display_cksum}
"
      fi
    fi
  done 3<"${_shimmer_manifest_file}"
fi

if test -n "${_shimmer_debug}"; then
  _shimmer_t_cksum_end="$(_shimmer_now)"
fi

# Sort verified profile scripts using sort -Vf on link_path (_shimmer_rel)
if test -n "${_shimmer_queue}"; then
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
      # Output in eval stream mode
      _shimmer_bname="${_shimmer_rel##*/}"

      # Emit pre-hook if configured
      if test -n "${SHIMMER_PROFILE_PRE_COMMAND:-}"; then
        printf '( SHIMMER_HOOK_SCRIPT="%s" SHIMMER_HOOK_TARGET="%s" SHIMMER_PRE_PATH="%s"; export SHIMMER_HOOK_SCRIPT SHIMMER_HOOK_TARGET SHIMMER_PRE_PATH; eval "%s" )\n' \
          "${_shimmer_bname}" \
          "${_shimmer_target}" \
          "${PATH}" \
          "${SHIMMER_PROFILE_PRE_COMMAND}"
      fi

      # Emit script sourcing
      printf '. "%s"\n' "${_shimmer_target}"

      # Emit post-hook if configured
      if test -n "${SHIMMER_PROFILE_POST_COMMAND:-}"; then
        printf '_shimmer_status=$?; ( SHIMMER_HOOK_SCRIPT="%s" SHIMMER_HOOK_TARGET="%s" SHIMMER_HOOK_STATUS="${_shimmer_status}" SHIMMER_PRE_PATH="%s"; export SHIMMER_HOOK_SCRIPT SHIMMER_HOOK_TARGET SHIMMER_HOOK_STATUS SHIMMER_PRE_PATH; eval "%s" ); unset _shimmer_status\n' \
          "${_shimmer_bname}" \
          "${_shimmer_target}" \
          "${PATH}" \
          "${SHIMMER_PROFILE_POST_COMMAND}"
      fi
    else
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
            read -r _shimmer_paused_resp || _shimmer_paused_resp="n"
          fi
          case "${_shimmer_paused_resp}" in
            "" | [Yy] | [Yy][Ee][Ss]) ;;
            *)
              unset _shimmer_seen_targets _shimmer_sm_file _shimmer_sm_out
              unset -f _shimmer_now _shimmer_diff _shimmer_stat_meta
              return 1 2>/dev/null || exit 1
              ;;
          esac
        fi

        _shimmer_t0="$(_shimmer_now)"
        # shellcheck disable=SC1090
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
        # shellcheck disable=SC1090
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
    fi
  done <<EOF
${_shimmer_sorted_queue}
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
  _shimmer_cksum_writable=0
  if test -f "${_shimmer_manifest_cksum_file}"; then
    test -w "${_shimmer_manifest_cksum_file}" && _shimmer_cksum_writable=1
  elif test -d "${_shimmer_manifest_dir}" && test -w "${_shimmer_manifest_dir}"; then
    _shimmer_cksum_writable=1
  fi
  if test "${_shimmer_cksum_writable}" -eq 1; then
    # Keep column header if was present
    if ! printf '%s' "${_shimmer_updated_manifest}" | grep -q '^#'; then
      _shimmer_updated_manifest="#type	real_path	spec_data	link_path
${_shimmer_updated_manifest}"
    fi
    printf '%s' "${_shimmer_updated_manifest}" >"${_shimmer_manifest_file}"
    _new_cksum="$(cksum "${_shimmer_manifest_file}" 2>/dev/null)"
    printf '%s\n' "${_new_cksum%% *}" >"${_shimmer_manifest_cksum_file}"
  fi
  unset _shimmer_cksum_writable
fi

if test -n "${_shimmer_updated}"; then
  printf 'shimmer: Integrity mismatch detected and updated:\n%b' "${_shimmer_updated}" >&2
elif test -n "${_shimmer_skipped}"; then
  printf 'shimmer: Integrity mismatch detected; skipped loading:\n%bRun `shimmer cksum` or investigate source changes.\n' "${_shimmer_skipped}" >&2
elif test -n "${_shimmer_mismatches}"; then
  printf 'shimmer: Integrity mismatch detected:\n%bPotential need for research or re-checksumming (run `shimmer cksum`).\n' "${_shimmer_mismatches}" >&2
fi

# Clean session teardown
unset _shimmer_manifest_dir _shimmer_manifest_file _shimmer_manifest_cksum_file
unset _shimmer_mode _shimmer_debug _shimmer_max_cksum _shimmer_can_update _shimmer_has_hires
unset _shimmer_stat_flag _shimmer_stat_fmt _shimmer_sm_file _shimmer_sm_out
unset _shimmer_mismatches _shimmer_updated _shimmer_skipped _shimmer_updated_manifest _shimmer_manifest_changed
unset _shimmer_t_cksum_start _shimmer_t_cksum_end _shimmer_t_load_sum _shimmer_cksum_dur _shimmer_load_dur _shimmer_total_ns _shimmer_total_dur
unset _shimmer_eval_mode _shimmer_queue _shimmer_seen_targets _shimmer_is_sourced _shimmer_arg _shimmer_sorted_queue _shimmer_sort_args _shimmer_bname _shimmer_pre_hook_path _shimmer_target_status
unset _shimmer_expected_manifest_cksum _shimmer_actual_manifest_cksum
unset _shimmer_type _shimmer_target _shimmer_expected_sig _shimmer_rel _shimmer_is_mismatch _shimmer_curr_sig _shimmer_display_cksum
unset _shimmer_meta _shimmer_curr_mtime _shimmer_curr_size _shimmer_exp_mtime _shimmer_rest _shimmer_exp_size _shimmer_exp_cksum _shimmer_curr_ck
unset _shimmer_t0 _shimmer_t1 _shimmer_dur _shimmer_abbrev_cksum _shimmer_paused_resp
unset -f _shimmer_now _shimmer_diff _shimmer_stat_meta
