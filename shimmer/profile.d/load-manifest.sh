#!/usr/bin/env sh
# shellcheck disable=SC2016,SC2317
# Shimmer session manifest loader
# Sourced in shell startup to validate and load package profile scripts

set -x
_shimmer_manifest_dir="${SHIMMER_MANIFEST_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}/shimmer}"
_shimmer_manifest_file="${_shimmer_manifest_dir}/manifest.tsv"
_shimmer_manifest_hash_file="${_shimmer_manifest_dir}/manifest.hash"

# Step 0: Manifest integrity check
if test -f "$_shimmer_manifest_file"; then
  if test ! -f "$_shimmer_manifest_hash_file"; then
    printf 'shimmer: CRITICAL INTEGRITY TAMPER on %s!\n' "$_shimmer_manifest_file" >&2
    printf '  Manifest hash sidecar %s is missing. Halting session startup.\n' "$_shimmer_manifest_hash_file" >&2
    return 1 2>/dev/null || exit 1
  fi

  read -r _expected_manifest_hash _ <"$_shimmer_manifest_hash_file" 2>/dev/null || _expected_manifest_hash=""
  _actual_manifest_hash="$(cksum "$_shimmer_manifest_file" 2>/dev/null)"
  _actual_manifest_hash="${_actual_manifest_hash%% *}"

  if test "$_actual_manifest_hash" != "$_expected_manifest_hash"; then
    printf 'shimmer: CRITICAL INTEGRITY TAMPER on %s!\n' "$_shimmer_manifest_file" >&2
    printf '  Manifest data has been modified. Halting session startup.\n' >&2
    return 1 2>/dev/null || exit 1
  fi
fi

_shimmer_mode="${SHIMMER_INTEGRITY_MODE:-warn}"
_shimmer_debug="${SHIMMER_DEBUG_MODE:-}"
_shimmer_max_hash="${SHIMMER_MAX_HASH:-1048576}"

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

if test "$_shimmer_mode" = "auto-update" && test "$_shimmer_can_update" -eq 0; then
  _shimmer_mode="warn"
fi

_shimmer_has_hires=0
if test -n "$_shimmer_debug"; then
  if date --help >/dev/null 2>&1; then
    _shimmer_has_hires=1
  fi
fi

_shimmer_stat_flag="-c"
_shimmer_stat_fmt='%Y:%s'
if ! stat -c '%Y:%s' / >/dev/null 2>&1; then
  _shimmer_stat_flag="-f"
  _shimmer_stat_fmt='%m:%z'
fi

_shimmer_now() {
  if test "$_shimmer_has_hires" -eq 1; then
    date +%s%N
  else
    date +%s
  fi
}

_shimmer_diff() {
  awk -v s="$1" -v e="$2" -v hires="$_shimmer_has_hires" 'BEGIN {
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

if test -f "$_shimmer_manifest_file"; then
  while IFS='	' read -r _type _target _expected_sig _rel <&3; do
    case "$_type" in
      P | B) ;;
      *) continue ;;
    esac

    _is_mismatch=0
    _curr_sig=""
    _display_hash=""

    if test -f "$_target"; then
      _meta="$(stat "$_shimmer_stat_flag" "$_shimmer_stat_fmt" "$_target" 2>/dev/null || true)"
      _curr_mtime="${_meta%%:*}"
      _curr_size="${_meta#*:}"

      _exp_mtime="${_expected_sig%%:*}"
      _rest="${_expected_sig#*:}"
      _exp_size="${_rest%%:*}"
      _exp_hash="${_rest#*:}"

      _curr_ck=""
      if test -n "$_exp_hash"; then
        if test "$_curr_mtime" != "$_exp_mtime" || test "$_curr_size" != "$_exp_size"; then
          _curr_ck="$(cksum "$_target" 2>/dev/null)"
          _curr_ck="${_curr_ck%% *}"
          if test "$_curr_ck" != "$_exp_hash"; then
            _is_mismatch=1
          fi
        else
          _curr_ck="$_exp_hash"
        fi
      else
        if test "$_curr_mtime" != "$_exp_mtime" || test "$_curr_size" != "$_exp_size"; then
          _is_mismatch=1
          if test -n "$_curr_size" && test "$_curr_size" -le "${_shimmer_max_hash:-1048576}" 2>/dev/null; then
            _curr_ck="$(cksum "$_target" 2>/dev/null)"
            _curr_ck="${_curr_ck%% *}"
          fi
        fi
      fi

      _curr_sig="${_curr_mtime}:${_curr_size}:${_curr_ck}"
      _display_hash="${_curr_ck:-${_curr_mtime}}"
    else
      _is_mismatch=1
      _display_hash="missing"
    fi

    if test "$_is_mismatch" -eq 1; then
      if test "$_shimmer_mode" = "halt"; then
        printf 'shimmer: Integrity mismatch on %s (expected %s, got %s). Halting session.\n' \
          "$_rel" "$_expected_sig" "${_curr_sig:-missing}" >&2
        exec 3<&-
        return 1 2>/dev/null || exit 1
      elif test "$_shimmer_mode" = "auto-update"; then
        _shimmer_updated="${_shimmer_updated}  - ${_rel} (updated signature: ${_curr_sig})\n"
        _expected_sig="$_curr_sig"
        _shimmer_manifest_changed=1
      elif test "$_shimmer_mode" = "skip"; then
        _shimmer_skipped="${_shimmer_skipped}  - ${_rel} (signature mismatch: skipped)\n"
      else
        _shimmer_mismatches="${_shimmer_mismatches}  - ${_rel} (checksum changed)\n"
      fi
    fi

    _shimmer_updated_manifest="${_shimmer_updated_manifest}${_type}	${_target}	${_expected_sig}	${_rel}
"

    if test "$_type" = "P"; then
      if test "$_shimmer_mode" = "skip" && test "$_is_mismatch" -eq 1; then
        :
      else
        if test -n "$_shimmer_debug"; then
          if test "$_shimmer_debug" = "stutter"; then
            printf 'continue stutter? [Y] ' >&2
            read -r _stutter_resp || _stutter_resp="n"
            case "$_stutter_resp" in
              "" | [Yy] | [Yy][Ee][Ss]) ;;
              *)
                exec 3<&-
                return 1 2>/dev/null || exit 1
                ;;
            esac
          fi

          _t0="$(_shimmer_now)"
          # shellcheck disable=SC1090
          . "$_target"
          _t1="$(_shimmer_now)"
          _dur="$(_shimmer_diff "$_t0" "$_t1")"
          _abbrev_hash="${_display_hash:-000000}"
          if test "${#_abbrev_hash}" -gt 7; then
            _abbrev_hash="$(printf '%.7s' "$_abbrev_hash")"
          fi
          printf '[%s] [%s] %s\n' "$_dur" "$_abbrev_hash" "$_rel"
        else
          # shellcheck disable=SC1090
          . "$_target"
        fi
      fi
    fi
  done 3<"$_shimmer_manifest_file"
fi

if test "$_shimmer_manifest_changed" -eq 1 && test -w "$_shimmer_manifest_file"; then
  printf '%s' "$_shimmer_updated_manifest" >"$_shimmer_manifest_file"
  _new_hash="$(cksum "$_shimmer_manifest_file" 2>/dev/null)"
  printf '%s\n' "${_new_hash%% *}" >"$_shimmer_manifest_hash_file"
fi

if test -n "$_shimmer_updated"; then
  printf 'shimmer: Integrity mismatch detected and updated:\n%b' "$_shimmer_updated" >&2
elif test -n "$_shimmer_skipped"; then
  printf 'shimmer: Integrity mismatch detected; skipped loading:\n%bRun `shimmer --mode=snapshot` or investigate source changes.\n' "$_shimmer_skipped" >&2
elif test -n "$_shimmer_mismatches"; then
  printf 'shimmer: Integrity mismatch detected:\n%bPotential need for research or re-hashing (run `shimmer --mode=snapshot`).\n' "$_shimmer_mismatches" >&2
fi

unset _shimmer_manifest_dir _shimmer_manifest_file _shimmer_manifest_hash_file
unset _shimmer_mode _shimmer_debug _shimmer_max_hash _shimmer_can_update _shimmer_has_hires
unset _shimmer_stat_flag _shimmer_stat_fmt
unset _shimmer_mismatches _shimmer_updated _shimmer_skipped _shimmer_updated_manifest _shimmer_manifest_changed
unset _shimmer_now _shimmer_diff
unset _expected_manifest_hash _actual_manifest_hash
unset _type _target _expected_sig _rel _is_mismatch _curr_sig _display_hash
unset _meta _curr_mtime _curr_size _exp_mtime _rest _exp_size _exp_hash _curr_ck
unset _t0 _t1 _dur _abbrev_hash _stutter_resp
