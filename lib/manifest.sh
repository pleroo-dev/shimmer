# shellcheck shell=sh

# @name manifest
# @brief Session manifest compilation and signature generation module.
# @description Compiles a deterministic, tamper-evident session manifest (manifest.tsv)
# and sidecar checksum file (manifest.cksum) recording file signatures.

MANIFEST__STAT_FLAG="${SHIMMER_STAT_FLAG:-}"
MANIFEST__STAT_FMT="${SHIMMER_STAT_FMT:-}"
_MANIFEST__META=""

# @description Extracts validated <mtime>:<size> metadata for a target file into _MANIFEST__META.
# @arg $1 string Path to target file
# @return 0 on valid single-line numeric metadata, 1 otherwise
_manifest__stat_meta() {
  _msm_file="${1:-}"
  _MANIFEST__META=""
  _msm_out=""

  if test -n "${MANIFEST__STAT_FLAG}" && test -n "${MANIFEST__STAT_FMT}"; then
    _msm_out="$(stat "${MANIFEST__STAT_FLAG}" "${MANIFEST__STAT_FMT}" "${_msm_file}" 2>/dev/null || true)"
    case "${_msm_out}" in
      [0-9]*:[0-9]*)
        case "${_msm_out}" in
          *:*:* | *[!0-9:]*) ;;
          *)
            _MANIFEST__META="${_msm_out}"
            return 0
            ;;
        esac
        ;;
    esac
  fi

  _msm_out="$(stat -c '%Y:%s' "${_msm_file}" 2>/dev/null || true)"
  case "${_msm_out}" in
    [0-9]*:[0-9]*)
      case "${_msm_out}" in
        *:*:* | *[!0-9:]*) ;;
        *)
          MANIFEST__STAT_FLAG="-c"
          MANIFEST__STAT_FMT='%Y:%s'
          _MANIFEST__META="${_msm_out}"
          return 0
          ;;
      esac
      ;;
  esac

  _msm_out="$(stat -f '%m:%z' "${_msm_file}" 2>/dev/null || true)"
  case "${_msm_out}" in
    [0-9]*:[0-9]*)
      case "${_msm_out}" in
        *:*:* | *[!0-9:]*) ;;
        *)
          MANIFEST__STAT_FLAG="-f"
          MANIFEST__STAT_FMT='%m:%z'
          _MANIFEST__META="${_msm_out}"
          return 0
          ;;
      esac
      ;;
  esac

  return 1
}

# @description Computes composite signature (mtime:size:[checksum]) for a target file.
# @arg $1 string Path to target file
# @arg $2 integer Maximum file size in bytes for checksum computation (default: 1048576)
# @return 0 on success, emits signature to stdout
manifest__compute_sig() {
  _sig_file="${1:-}"
  _max_cksum="${2:-1048576}"

  _manifest__stat_meta "${_sig_file}" || true
  if test -n "${_MANIFEST__META}"; then
    _mtime="${_MANIFEST__META%%:*}"
    _size="${_MANIFEST__META#*:}"
  else
    _mtime=""
    _size=""
  fi
  _ck=""

  if test -n "${_size}" && test "${_max_cksum}" -gt 0 && test "${_size}" -le "${_max_cksum}" 2>/dev/null; then
    _ck="$(cksum "${_sig_file}" 2>/dev/null)"
    _ck="${_ck%% *}"
  fi

  printf '%s:%s:%s\n' "${_mtime}" "${_size}" "${_ck}"
  return 0
}

# @description Resolves a symlink by one hop without following nested symlinks.
# @arg $1 string Path to symlink
# @return 0 on success emitting canonical one-hop path, 1 on failure
_manifest__resolve_hop() {
  _mrh_link="${1}"
  _mrh_raw="$(readlink "${_mrh_link}" 2>/dev/null || true)"
  test -n "${_mrh_raw}" || return 1
  case "${_mrh_raw}" in
    /*) _mrh_full="${_mrh_raw}" ;;
    *) _mrh_full="${_mrh_link%/*}/${_mrh_raw}" ;;
  esac
  _mrh_dir="$(cd "${_mrh_full%/*}" 2>/dev/null && pwd -P)" || return 1
  printf '%s/%s\n' "${_mrh_dir}" "${_mrh_full##*/}"
  return 0
}

# @description Compiles session manifest and sidecar cksum for managed symlinks.
# @arg $1 string Target directory
# @arg $2 string Source directory
# @arg $3 string State directory
# @arg $4 integer Maximum cksum size threshold
# @return 0 on success
manifest__compile() {
  _tgt_dir="${1:-}"
  _src_dir="${2:-}"
  _state_dir="${3:-}"
  _max_cksum="${4:-1048576}"

  _m_dir="${SHIMMER_MANIFEST_DIR:-${_state_dir}/shimmer}"
  test -d "${_m_dir}" || mkdir -p "${_m_dir}"
  _m_file="${_m_dir}/manifest.tsv"
  _h_file="${_m_dir}/manifest.cksum"

  _entries="#type	real_path	spec_data	link_path
"

  # Resolve sources for checking ownership
  _known_sources=""
  if command -v source__read >/dev/null 2>&1; then
    source__read ""
    _known_sources="${SOURCE__ACTIVE_SOURCES}"
  fi
  if test -z "${_known_sources}" && test -n "${_src_dir}"; then
    _canon_fb="$(realpath "${_src_dir}" 2>/dev/null || printf '%s' "${_src_dir}")"
    _known_sources="${_canon_fb}	50	-	0"
  fi

  _seen_profile_targets=""

  for _cat in profile.d bin; do
    _cat_dir="${_tgt_dir}/${_cat}"
    test -d "${_cat_dir}" || continue
    _type_code="B"
    test "${_cat}" = "profile.d" && _type_code="P"

    _cat_items=""
    for _item in "${_cat_dir}"/*; do
      test -L "${_item}" || continue
      case "${_item}" in
        */load-manifest.sh | *--load-manifest.sh) continue ;;
      esac

      _hop_tgt="$(_manifest__resolve_hop "${_item}" || true)"
      _real_tgt="$(realpath "${_item}" 2>/dev/null || readlink "${_item}" 2>/dev/null || printf '%s' "${_item}")"

      _is_owned=0
      if test -n "${_known_sources}"; then
        while IFS='	' read -r _s_root _s_seq _s_pfx _s_custom; do
          test -n "${_s_root}" || continue
          case "${_hop_tgt}" in
            "${_s_root}"/*)
              _is_owned=1
              break
              ;;
          esac
          case "${_real_tgt}" in
            "${_s_root}"/*)
              _is_owned=1
              break
              ;;
          esac
        done <<EOF
${_known_sources}
EOF
      elif test -n "${_src_dir}"; then
        case "${_hop_tgt}" in
          "${_src_dir}"/*) _is_owned=1 ;;
        esac
        case "${_real_tgt}" in
          "${_src_dir}"/*) _is_owned=1 ;;
        esac
      fi

      test "${_is_owned}" -eq 1 || continue
      test -f "${_real_tgt}" || continue

      _rel_name="${_cat}/${_item##*/}"
      _cat_items="${_cat_items}${_rel_name}	${_real_tgt}
"
    done

    test -n "${_cat_items}" || continue

    if test "${_cat}" = "profile.d"; then
      if printf 'a\n' | sort -V >/dev/null 2>&1; then
        _cat_items="$(printf '%s' "${_cat_items}" | sort -Vf -t'	' -k1,1)"
      else
        _cat_items="$(printf '%s' "${_cat_items}" | sort -f -t'	' -k1,1)"
      fi
    fi

    while IFS='	' read -r _rel_name _real_tgt; do
      test -n "${_rel_name}" || continue
      if test "${_cat}" = "profile.d"; then
        case "
${_seen_profile_targets}
" in
          *"
${_real_tgt}
"*)
            log__warn "Skipping duplicate profile.d target ${_real_tgt} via ${_rel_name}"
            continue
            ;;
        esac
        _seen_profile_targets="${_seen_profile_targets}${_real_tgt}
"
      fi

      _sig="$(manifest__compute_sig "${_real_tgt}" "${_max_cksum}")"
      _entries="${_entries}${_type_code}	${_real_tgt}	${_sig}	${_rel_name}
"
    done <<EOF
${_cat_items}
EOF
  done

  printf '%s' "${_entries}" >"${_m_file}"
  _manifest_ck="$(cksum "${_m_file}" 2>/dev/null)"
  printf '%s\n' "${_manifest_ck%% *}" >"${_h_file}"
  return 0
}
