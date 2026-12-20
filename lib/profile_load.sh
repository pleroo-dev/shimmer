# shellcheck shell=sh disable=SC2016

# @name profile_load
# @brief Read-only session manifest verifier and POSIX startup stream emitter.
# @description Validates `#shimmer-manifest-v1` snapshots lock-free, applies
# optional prefix/glob profile filters, enforces `halt`/`skip`/`warn` integrity
# modes, and emits flat POSIX shell statements suitable for `. <(...)` and
# `eval "$(...)"`.

# @description Single-quotes a string for literal POSIX shell evaluation.
# @arg $1 string Raw text
_profile_load__quote_word() (
  printf "'"
  _pl_word="$1"
  while :; do
    case "${_pl_word}" in
      *"'"*)
        printf '%s%s' "${_pl_word%%"'"*}" "'\\''"
        _pl_word="${_pl_word#*"'"}"
        ;;
      *) break ;;
    esac
  done
  printf "%s'" "${_pl_word}"
)

# @description Prints current epoch timestamp in nanoseconds or seconds.
# @arg $1 integer 1 for nanosecond precision, 0 for second precision
_profile_load__now() {
  if test "$1" -eq 1; then
    date +%s%N
  else
    date +%s
  fi
}

# @description Tests whether a profile link basename matches any quoted filter.
# Plain filters match as prefixes; filters containing *, ?, or [ match as globs.
# @arg $1 string Profile link basename (link_path with leading profile.d/ stripped)
# @arg $2 string Single-quoted filter words from opts__normalize
# @return 0 on match, 1 otherwise
_profile_load__matches_filters() {
  _pl_bname="$1"
  eval "set -- $2"
  for _pl_f in "$@"; do
    case "${_pl_f}" in
      *'*'* | *'?'* | *'['*) _pl_pat="${_pl_f}" ;;
      *) _pl_pat="${_pl_f}*" ;;
    esac
    # shellcheck disable=SC2254 # Dynamic POSIX case glob matching is intentional.
    case "${_pl_bname}" in
      ${_pl_pat}) return 0 ;;
    esac
  done
  return 1
}

# @description Emits helper functions and state initialization for timed/paused debug modes.
# @arg $1 integer 1 for nanosecond precision, 0 for second precision
_profile_load__emit_debug_setup() {
  printf '_shimmer_t_load_sum=0\n'
  if test "$1" -eq 1; then
    printf '_shimmer_now() { date +%%s%%N; }\n'
    printf '_shimmer_diff() { awk -v s="$1" -v e="$2" '\''BEGIN { printf "%%.3fs\\n", (e - s) / 1000000000 }'\''; }\n'
  else
    printf '_shimmer_now() { date +%%s; }\n'
    printf '_shimmer_diff() { awk -v s="$1" -v e="$2" '\''BEGIN { printf "%%ds\\n", (e - s) }'\''; }\n'
  fi
  printf '_shimmer_debug_teardown() { unset _shimmer_t_load_sum _shimmer_t0 _shimmer_t1 _shimmer_dur _shimmer_status _shimmer_pre_hook_path _shimmer_paused_resp _shimmer_cksum_dur _shimmer_load_dur _shimmer_total_dur; unset -f _shimmer_now _shimmer_diff _shimmer_debug_teardown 2>/dev/null || true; }\n'
}

# @description Emits POSIX statements to source one verified profile entry.
# @arg $1 string Relative link_path (e.g. profile.d/50--...)
# @arg $2 string Canonical target file path
# @arg $3 string Display checksum
# @arg $4 string Debug mode ("", "timed", or "paused")
_profile_load__emit_entry() {
  _pl_e_rel="$1"
  _pl_e_target="$2"
  _pl_e_cksum="$3"
  _pl_e_debug="$4"
  _pl_e_qtarget="$(_profile_load__quote_word "${_pl_e_target}")"
  _pl_e_pre="${SHIMMER_PROFILE_PRE_COMMAND:-}"
  _pl_e_post="${SHIMMER_PROFILE_POST_COMMAND:-}"

  if test -z "${_pl_e_debug}" && test -z "${_pl_e_pre}" && test -z "${_pl_e_post}"; then
    printf '. %s\n' "${_pl_e_qtarget}"
    return 0
  fi

  _pl_e_bname="${_pl_e_rel##*/}"
  _pl_e_qbname="$(_profile_load__quote_word "${_pl_e_bname}")"

  if test "${_pl_e_debug}" = "paused"; then
    printf "printf 'continue paused? [Y] ' >&2\n"
    printf 'if test -r /dev/tty && test -t 1; then read -r _shimmer_paused_resp </dev/tty || _shimmer_paused_resp=n; else read -r _shimmer_paused_resp || _shimmer_paused_resp=n; fi\n'
    printf 'case "${_shimmer_paused_resp}" in "" | [Yy] | [Yy][Ee][Ss]) ;; *) _shimmer_debug_teardown; return 1 2>/dev/null || exit 1 ;; esac\n'
  fi

  if test -n "${_pl_e_pre}" || test -n "${_pl_e_post}"; then
    printf '_shimmer_pre_hook_path="${PATH}"\n'
  fi

  if test -n "${_pl_e_pre}"; then
    printf '( SHIMMER_HOOK_SCRIPT=%s SHIMMER_HOOK_TARGET=%s SHIMMER_PRE_PATH="${_shimmer_pre_hook_path}"; export SHIMMER_HOOK_SCRIPT SHIMMER_HOOK_TARGET SHIMMER_PRE_PATH; eval %s )\n' \
      "${_pl_e_qbname}" \
      "${_pl_e_qtarget}" \
      "$(_profile_load__quote_word "${_pl_e_pre}")"
  fi

  if test -n "${_pl_e_debug}"; then
    _pl_e_abbrev="${_pl_e_cksum:-000000}"
    if test "${#_pl_e_abbrev}" -gt 7; then
      _pl_e_abbrev="$(printf '%.7s' "${_pl_e_abbrev}")"
    fi
    printf '_shimmer_t0="$(_shimmer_now)"\n'
    printf '. %s\n' "${_pl_e_qtarget}"
    printf '_shimmer_status=$?\n'
    printf '_shimmer_t1="$(_shimmer_now)"\n'
    printf '_shimmer_dur="$(_shimmer_diff "${_shimmer_t0}" "${_shimmer_t1}")"\n'
    printf '_shimmer_t_load_sum=$((_shimmer_t_load_sum + (_shimmer_t1 - _shimmer_t0)))\n'
    printf "printf '[%%s] [%%s] %%s\\\\n' \"\${_shimmer_dur}\" %s %s\n" \
      "$(_profile_load__quote_word "${_pl_e_abbrev}")" \
      "$(_profile_load__quote_word "${_pl_e_rel}")"
  else
    printf '. %s\n' "${_pl_e_qtarget}"
  fi

  if test -n "${_pl_e_post}"; then
    if test -z "${_pl_e_debug}"; then
      printf '_shimmer_status=$?\n'
    fi
    printf '( SHIMMER_HOOK_SCRIPT=%s SHIMMER_HOOK_TARGET=%s SHIMMER_HOOK_STATUS="${_shimmer_status}" SHIMMER_PRE_PATH="${_shimmer_pre_hook_path}"; export SHIMMER_HOOK_SCRIPT SHIMMER_HOOK_TARGET SHIMMER_HOOK_STATUS SHIMMER_PRE_PATH; eval %s )\n' \
      "${_pl_e_qbname}" \
      "${_pl_e_qtarget}" \
      "$(_profile_load__quote_word "${_pl_e_post}")"
    printf 'unset _shimmer_status\n'
  elif test -n "${_pl_e_debug}"; then
    printf 'unset _shimmer_status\n'
  fi

  if test -n "${_pl_e_pre}" || test -n "${_pl_e_post}"; then
    printf 'unset _shimmer_pre_hook_path\n'
  fi
}

# @description Emits the debug timing summary and tears down emitted debug helpers/vars.
# @arg $1 integer Elapsed cksum verification phase duration (ns or s)
_profile_load__emit_debug_summary() {
  printf '_shimmer_cksum_dur="$(_shimmer_diff 0 %s)"\n' "$1"
  printf '_shimmer_load_dur="$(_shimmer_diff 0 "${_shimmer_t_load_sum}")"\n'
  printf '_shimmer_total_dur="$(_shimmer_diff 0 "$((%s + _shimmer_t_load_sum))")"\n' "$1"
  printf "printf '[%%s cksum] [%%s load] [%%s total]\\\\n' \"\${_shimmer_cksum_dur}\" \"\${_shimmer_load_dur}\" \"\${_shimmer_total_dur}\"\n"
  printf '_shimmer_debug_teardown\n'
}

# @description Verifies manifest.tsv read-only and emits POSIX profile sourcing statements.
# @arg $1 string Resolved state directory (used when SHIMMER_MANIFEST_DIR is unset)
# @arg $2 string Single-quoted filter operands (empty string for unfiltered)
# @return 0 on success (including missing manifest.tsv), 1 on tamper or halt mismatch
profile_load__run() (
  _pl_state_dir="${1:-${XDG_STATE_HOME:-${HOME}/.local/state}}"
  _pl_filters="${2:-}"
  _pl_manifest_dir="${SHIMMER_MANIFEST_DIR:-${_pl_state_dir}/shimmer}"
  _pl_manifest_file="${_pl_manifest_dir}/manifest.tsv"

  test -f "${_pl_manifest_file}" || return 0

  _pl_mode="${SHIMMER_INTEGRITY_MODE:-warn}"
  case "${_pl_mode}" in
    halt | skip | warn) ;;
    auto-update)
      log__warn "SHIMMER_INTEGRITY_MODE=auto-update is retired in v2; degrading to 'warn'. Run 'shimmer cksum' to update manifest signatures."
      _pl_mode="warn"
      ;;
    *) _pl_mode="warn" ;;
  esac

  case "${SHIMMER_DEBUG_MODE:-}" in
    timed) _pl_debug="timed" ;;
    paused) _pl_debug="paused" ;;
    *) _pl_debug="" ;;
  esac

  _pl_has_hires=0
  _pl_t_cksum_start=0
  _pl_t_cksum_end=0
  if test -n "${_pl_debug}"; then
    _pl_test_date="$(date +%s%N 2>/dev/null || true)"
    case "${_pl_test_date}" in
      *[!0-9]* | "") ;;
      *) _pl_has_hires=1 ;;
    esac
    _pl_t_cksum_start="$(_profile_load__now "${_pl_has_hires}")"
  fi

  _pl_snapshot="$(mktemp "${TMPDIR:-/tmp}/shimmer-profile-load.XXXXXX")" || return 1
  trap 'rm -f "${_pl_snapshot}"' EXIT
  trap 'exit 1' HUP INT TERM

  if ! manifest__verify_snapshot "${_pl_manifest_file}" "${_pl_snapshot}"; then
    printf 'shimmer: CRITICAL INTEGRITY TAMPER on %s! Invalid manifest snapshot (if upgrading from a legacy manifest, run `shimmer cksum`); halting session startup.\n' \
      "${_pl_manifest_file}" >&2
    printf 'return 1 2>/dev/null || exit 1\n'
    return 1
  fi

  _pl_mismatches=""
  _pl_skipped=""
  _pl_queue=""

  while IFS='	' read -r _pl_type _pl_target _pl_expected_sig _pl_rel; do
    case "${_pl_type}" in
      P | B) ;;
      *) continue ;;
    esac

    if test -n "${_pl_filters}"; then
      test "${_pl_type}" = "P" || continue
      _profile_load__matches_filters "${_pl_rel#profile.d/}" "${_pl_filters}" || continue
    fi

    _pl_is_mismatch=0
    _pl_missing=0
    _pl_curr_sig=""
    _pl_display_cksum=""

    if test -f "${_pl_target}"; then
      _manifest__stat_meta "${_pl_target}" || true
      if test -n "${_MANIFEST__META}"; then
        _pl_curr_mtime="${_MANIFEST__META%%:*}"
        _pl_curr_size="${_MANIFEST__META#*:}"
      else
        _pl_curr_mtime=""
        _pl_curr_size=""
      fi

      _pl_exp_mtime="${_pl_expected_sig%%:*}"
      _pl_rest="${_pl_expected_sig#*:}"
      _pl_exp_size="${_pl_rest%%:*}"
      _pl_exp_cksum="${_pl_rest#*:}"

      _pl_curr_ck=""
      if test -n "${_pl_exp_cksum}"; then
        if _pl_curr_ck="$(cksum <"${_pl_target}")"; then
          _pl_curr_ck="${_pl_curr_ck%% *}"
        else
          _pl_curr_ck=""
        fi
        if test "${_pl_curr_ck}" != "${_pl_exp_cksum}"; then
          _pl_is_mismatch=1
        fi
      elif test "${_pl_curr_mtime}" != "${_pl_exp_mtime}" ||
        test "${_pl_curr_size}" != "${_pl_exp_size}"; then
        _pl_is_mismatch=1
      fi

      _pl_curr_sig="${_pl_curr_mtime}:${_pl_curr_size}:${_pl_curr_ck}"
      _pl_display_cksum="${_pl_curr_ck:-${_pl_curr_mtime}}"
    else
      _pl_missing=1
      _pl_is_mismatch=1
      _pl_display_cksum="missing"
    fi

    if test "${_pl_is_mismatch}" -eq 1; then
      if test "${_pl_mode}" = "halt"; then
        printf 'shimmer: Integrity mismatch on %s (expected %s, got %s). Halting session.\n' \
          "${_pl_rel}" "${_pl_expected_sig}" "${_pl_curr_sig:-missing}" >&2
        printf 'return 1 2>/dev/null || exit 1\n'
        return 1
      elif test "${_pl_missing}" -eq 1; then
        if test "${_pl_mode}" = "skip"; then
          _pl_skipped="${_pl_skipped}  - ${_pl_rel} (missing: skipped)
"
        else
          _pl_mismatches="${_pl_mismatches}  - ${_pl_rel} (missing: skipped)
"
        fi
      elif test "${_pl_mode}" = "skip"; then
        _pl_skipped="${_pl_skipped}  - ${_pl_rel} (signature mismatch: skipped)
"
      else
        _pl_mismatches="${_pl_mismatches}  - ${_pl_rel} (checksum changed)
"
      fi
    fi

    if test "${_pl_type}" = "P" && test "${_pl_missing}" -eq 0; then
      if test "${_pl_mode}" = "skip" && test "${_pl_is_mismatch}" -eq 1; then
        :
      else
        _pl_queue="${_pl_queue}${_pl_rel}	${_pl_target}	${_pl_display_cksum}
"
      fi
    fi
  done <"${_pl_snapshot}"

  if test -n "${_pl_debug}"; then
    _pl_t_cksum_end="$(_profile_load__now "${_pl_has_hires}")"
    _pl_cksum_delta=$((_pl_t_cksum_end - _pl_t_cksum_start))
    _profile_load__emit_debug_setup "${_pl_has_hires}"
  fi

  if test -n "${_pl_queue}"; then
    if printf 'a\n' | sort -V >/dev/null 2>&1; then
      _pl_sorted_queue="$(printf '%s' "${_pl_queue}" | sort -Vf -t'	' -k1,1)"
    else
      _pl_sorted_queue="$(printf '%s' "${_pl_queue}" | sort -f -t'	' -k1,1)"
    fi

    _pl_seen_targets=""
    while IFS='	' read -r _pl_rel _pl_target _pl_display_cksum; do
      test -n "${_pl_rel}" || continue
      case "
${_pl_seen_targets}
" in
        *"
${_pl_target}
"*)
          continue
          ;;
      esac
      _pl_seen_targets="${_pl_seen_targets}${_pl_target}
"
      _profile_load__emit_entry "${_pl_rel}" "${_pl_target}" "${_pl_display_cksum}" "${_pl_debug}"
    done <<EOF
${_pl_sorted_queue}
EOF
  fi

  if test -n "${_pl_debug}"; then
    _profile_load__emit_debug_summary "${_pl_cksum_delta}"
  fi

  if test -n "${_pl_skipped}"; then
    printf 'shimmer: Integrity mismatch detected; skipped loading:\n%sRun `shimmer cksum` or investigate source changes.\n' "${_pl_skipped}" >&2
  fi
  if test -n "${_pl_mismatches}"; then
    printf 'shimmer: Integrity mismatch detected:\n%sPotential need for research or re-checksumming (run `shimmer cksum`).\n' "${_pl_mismatches}" >&2
  fi

  return 0
)
