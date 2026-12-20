# shellcheck shell=sh

# @name link
# @brief Relative symlink management and collision resolution module for shimmer.
# @description Discovers package subdirectories, detects internal and external
# collisions, and creates relative symlinks according to namespacing rules.

# @description Resolves a directory path without creating missing components.
# @arg $1 string Directory path, relative to the physical working directory
# @return 0 on success emitting the absolute path, 1 for an unusable ancestor
link__canonical_dir() (
  case "$1" in
    /*) _canonical_dir=/ ;;
    *) _canonical_dir="$(pwd -P)" || return 1 ;;
  esac
  _remaining="$1"
  while test -n "${_remaining}"; do
    _component="${_remaining%%/*}"
    case "${_remaining}" in
      */*) _remaining="${_remaining#*/}" ;;
      *) _remaining="" ;;
    esac
    case "${_component}" in
      "" | .) continue ;;
      ..)
        _canonical_dir="${_canonical_dir%/*}"
        _canonical_dir="${_canonical_dir:-/}"
        ;;
      *)
        _next="${_canonical_dir%/}/${_component}"
        if test -e "${_next}" || test -L "${_next}"; then
          _canonical_dir="$(cd -P "${_next}" 2>/dev/null && pwd -P)" || return 1
        else
          _canonical_dir="${_next}"
        fi
        ;;
    esac
  done
  printf '%s\n' "${_canonical_dir}"
)

# @description Computes relative path from source directory to target file/dir.
# @arg $1 string Origin directory
# @arg $2 string Target destination path
# @return 0 on success, emits relative path to stdout
link__make_relative() {
  _from="${1%/}"
  _to="${2%/}"

  case "${_to}" in
    "${_from}"/*)
      printf '%s\n' "${_to#"${_from}"/}"
      return 0
      ;;
  esac

  _common="${_from}"
  _up=""
  while test -n "${_common}" && test "${_common}" != "/"; do
    case "${_to}" in
      "${_common}"/*) break ;;
    esac
    case "${_common}" in
      */*) _common="${_common%/*}" ;;
      *) _common="" ;;
    esac
    _up="../${_up}"
  done

  if test -z "${_common}" || test "${_common}" = "/"; then
    _rel="${_up}${_to#/}"
  else
    _rel="${_up}${_to#"${_common}"/}"
  fi
  printf '%s\n' "${_rel}"
  return 0
}

# @description Formats external collision warnings using awk.
# @arg $1 string Category name
# @arg $2 string Target root directory
# @arg $3 string Source root directory
# @return Formatted warnings on stdout
_link__format_external_warnings() {
  awk -F'\t' -v cat="$1" -v tgt="$2" -v src="$3" '
    NF >= 2 {
      b = $1
      p = $2
      printf("Found multiple %s/%s sources beneath %s(external) and %s(%s). Kept external %s/%s; linked source as %s--%s.\n", cat, b, tgt, src, p, cat, b, p, b)
    }
  '
}

# @description Formats internal collision warnings using awk.
# @arg $1 string Source root directory
# @return Formatted warnings on stdout
_link__format_internal_collisions() {
  awk -F'\t' -v src="$1" '
    NF >= 3 {
      cat = $1
      b = $2
      p = $3
      root = $4
      key = cat "/" b
      if (key in seen) {
        if (index(" " pkgs[key] " ", " " p " ") == 0) {
          pkgs[key] = pkgs[key] " " p
          links[key] = links[key] " " p "--" b
        }
      } else {
        seen[key] = 1
        pkgs[key] = p
        links[key] = p "--" b
        order[n++] = key
        srcs[key] = (root != "" ? root : src)
      }
    }
    END {
      for (i = 0; i < n; i++) {
        k = order[i]
        printf("Found multiple %s sources beneath %s(%s). They have been linked as %s.\n", k, srcs[k], pkgs[k], links[k])
      }
    }
  '
}

# @description Computes default <parent>-<source_basename> prefix for a canonical path.
# @arg $1 string Canonical directory path
# @return 0 on success, emits default prefix to stdout
_link__default_prefix() {
  if command -v source__default_prefix >/dev/null 2>&1; then
    source__default_prefix "${1}"
    return 0
  fi
  _ldp_path="${1%/}"
  _ldp_base="${_ldp_path##*/}"
  _ldp_parent="${_ldp_path%/*}"
  if test "${_ldp_parent}" = "${_ldp_path}"; then
    _ldp_parent=""
  fi
  _ldp_parent_base="${_ldp_parent##*/}"
  if test -n "${_ldp_parent_base}"; then
    printf '%s-%s\n' "${_ldp_parent_base}" "${_ldp_base}"
  else
    printf '%s\n' "${_ldp_base:--}"
  fi
  return 0
}

# @description Resolves all source roots with attributes (source, seq, prefix, custom) for processing.
# If sources are configured in sources.list, returns them.
# Otherwise, if $1 (legacy source_dir) is provided, uses it as a single source with seq 50 and <parent>-<basename> default prefix.
# @arg $1 string Fallback source directory
# @return 0 on success, emits tab-separated: path\tsequence\tprefix\tcustom to stdout
_link__get_sources() {
  _fallback_src="${1:-}"

  # Read active sources from sources.list if available
  if command -v source__read >/dev/null 2>&1; then
    source__read "" || return 1
    if test -n "${SOURCE__ACTIVE_SOURCES}"; then
      printf '%s' "${SOURCE__ACTIVE_SOURCES}" | sort -t'	' -k2,2n
      return 0
    fi
  fi

  # Fallback to single directory if provided
  if test -n "${_fallback_src}"; then
    _fb_canon="$(realpath "${_fallback_src}" 2>/dev/null || printf '%s' "${_fallback_src}")"
    _fb_pfx="$(_link__default_prefix "${_fb_canon}")"
    printf '%s	50	%s	0\n' "${_fb_canon}" "${_fb_pfx}"
    return 0
  fi

  return 1
}

# @description Resolves a symlink by one hop without following further symlinks.
# @arg $1 string Path to symlink
# @return 0 on success emitting canonical one-hop path, 1 on failure
link__resolve_hop() {
  _rh_link="${1}"
  _rh_raw="$(readlink "${_rh_link}" 2>/dev/null || true)"
  test -n "${_rh_raw}" || return 1
  case "${_rh_raw}" in
    /*) _rh_full="${_rh_raw}" ;;
    *)
      case "${_rh_link}" in
        */*) _rh_full="${_rh_link%/*}/${_rh_raw}" ;;
        *) _rh_full="./${_rh_raw}" ;;
      esac
      ;;
  esac
  _rh_dir="$(link__canonical_dir "${_rh_full%/*}/")" || return 1
  printf '%s/%s\n' "${_rh_dir%/}" "${_rh_full##*/}"
  return 0
}

# @description Rejects categories that are not direct, non-symlink target children.
link__check_category() {
  case "$2" in
    "" | . | .. | */*)
      log__err "Invalid target category: $2"
      return 1
      ;;
  esac
  if test -L "$1/$2" || { test -e "$1/$2" && ! test -d "$1/$2"; }; then
    log__err "Target category is not a directory owned by the target: $1/$2"
    return 1
  fi
}

# @description Rejects paths that cannot be represented in the link plan.
_link__check_plan_path() {
  case "$1" in
    *'	'* | *'
'*)
      log__err "Link plan paths must not contain tabs or newlines: $1"
      return 1
      ;;
  esac
}

# @description Tests whether a symlink points into a source or matches a trusted prior pair.
link__is_owned() (
  test -L "$1" || return 1
  _owned_hop="$(link__resolve_hop "$1")" || _owned_hop=""
  _owned_real="$(realpath "$1" 2>/dev/null)" || _owned_real=""
  while IFS='	' read -r _owned_root _owned_attrs; do
    test -n "${_owned_root}" || continue
    case "${_owned_hop}" in "${_owned_root}"/*) return 0 ;; esac
    case "${_owned_real}" in "${_owned_root}"/*) return 0 ;; esac
  done <<EOF
$2
EOF
  if test -n "${3:-}"; then
    while IFS='	' read -r _owned_link _owned_target; do
      test "$1" = "$4/${_owned_link}" || continue
      if test "${_owned_target}" = "${_owned_hop}" || test "${_owned_target}" = "${_owned_real}"; then
        return 0
      fi
    done <<EOF
$3
EOF
  fi
  return 1
)

# @description Applies relative symlinks for all packages and categories across all sources.
# @description Computes zero-padding width (minimum 2) from configured source sequences.
# @arg $1 string Tab-separated configured source rows
# @return 0 on success, emits integer width to stdout
_link__pad_width() {
  _pw_max=0
  while IFS='	' read -r _pw_root _pw_seq _pw_pfx _pw_custom; do
    test -n "${_pw_root}" || continue
    case "${_pw_seq}" in
      "" | *[!0-9]*) _pw_seq=50 ;;
    esac
    if test "${_pw_seq}" -gt "${_pw_max}"; then
      _pw_max="${_pw_seq}"
    fi
  done <<EOF
${1:-}
EOF
  _pw_width="${#_pw_max}"
  if test "${_pw_width}" -lt 2; then
    _pw_width=2
  fi
  printf '%s\n' "${_pw_width}"
}

# @description Discovers candidate source files for a single category across configured roots.
# Populates _candidate_files and _candidate_basenames in the caller's subshell scope.
# @arg $1 string Category name
# @return 0 on success, non-zero on unsafe plan path
_link__discover_candidates() {
  _dc_cat="$1"
  _candidate_files=""
  _candidate_basenames=""

  # Iterate over sources in sequence order
  while IFS='	' read -r _source_root _source_seq _source_pfx _source_custom; do
    test -n "${_source_root}" || continue
    case "${_source_seq}" in
      "" | *[!0-9]*) _source_seq=50 ;;
    esac
    if test -z "${_source_pfx}" || test "${_source_pfx}" = "-"; then
      _source_pfx="$(_link__default_prefix "${_source_root}")"
      _source_custom=0
    fi
    _custom_flag="${_source_custom:-0}"

    _scan_root="${_source_root}"
    if test "${_source_root}" = "${LINK__OVERLAY_DIR:-}"; then
      _scan_root="${LINK__OVERLAY_STAGE}"
    fi
    if test ! -d "${_scan_root}"; then
      log__warn "Source directory does not exist or is unmounted: ${_source_root}"
      continue
    fi

    # Check root-level category directory (self-package or refactor overlay)
    if test -d "${_scan_root}/${_dc_cat}"; then
      _root_pkg="${_source_root##*/}"
      for _file in "${_scan_root}/${_dc_cat}"/*; do
        test -e "${_file}" || continue
        _link__check_plan_path "${_file}" || return 1
        _bname="${_file##*/}"
        _candidate_files="${_candidate_files}${_root_pkg}	${_bname}	${_source_root}/${_dc_cat}/${_bname}	${_source_pfx}	${_source_root}	${_source_seq}	${_custom_flag}	1
"
        _candidate_basenames="${_candidate_basenames}${_bname}
"
      done
    fi

    for _pkg_dir in "${_scan_root}"/*; do
      test -d "${_pkg_dir}" || continue
      _pkg="${_pkg_dir##*/}"
      case "${_pkg}" in
        .* | _*) continue ;;
      esac

      _cat_dir="${_pkg_dir}/${_dc_cat}"
      test -d "${_cat_dir}" || continue

      for _file in "${_cat_dir}"/*; do
        test -e "${_file}" || continue
        _link__check_plan_path "${_file}" || return 1
        _bname="${_file##*/}"
        _candidate_files="${_candidate_files}${_pkg}	${_bname}	${_source_root}/${_pkg}/${_dc_cat}/${_bname}	${_source_pfx}	${_source_root}	${_source_seq}	${_custom_flag}	0
"
        _candidate_basenames="${_candidate_basenames}${_bname}
"
      done
    done
  done <<EOF
${_configured_sources}
EOF
}

# @description Identifies unmanaged target entries colliding with bare non-profile destinations.
# Sets _external_basenames and appends warnings to _all_external_warnings in the caller's subshell.
# @arg $1 string Category name
# @arg $2 string Target category directory
# @return 0 on success
_link__detect_external_collisions() {
  _dec_cat="$1"
  _dec_subdir="$2"
  _ext_collisions=""
  _external_basenames=""

  if test "${_dec_cat}" = "profile.d" || test -z "${_candidate_files}"; then
    return 0
  fi

  _old_ifs="${IFS}"
  IFS='	'
  while read -r _p _b _f _pfx _root _seq _custom _is_root; do
    test -n "${_p}" || continue
    if test "${_custom}" = 1 && test "${_is_root}" != 1; then
      continue
    fi
    _dest="${_dec_subdir}/${_b}"
    if { test -e "${_dest}" || test -L "${_dest}"; } &&
      ! link__is_owned "${_dest}" "${_ownership_sources}" "${_prior_links}" "${_tgt_dir}"; then
      _ext_collisions="${_ext_collisions}${_b}	${_p}
"
    fi
  done <<EOF
${_candidate_files}
EOF
  IFS="${_old_ifs}"

  if test -n "${_ext_collisions}"; then
    _external_basenames="$(printf '%s' "${_ext_collisions}" | awk -F'\t' '{print $1}' | sort -u)"
    _ext_warn="$(printf '%s' "${_ext_collisions}" | _link__format_external_warnings "${_dec_cat}" "${_tgt_dir}" "${_src_dir}")"
    _all_external_warnings="${_all_external_warnings}${_ext_warn}
"
  fi
}

# @description Computes and validates final symlink destinations for a single category.
# Appends dest\tsrc rows to _plan and internal conflicts to _all_collisions in the caller's subshell.
# @arg $1 string Category name
# @arg $2 string Target category directory
# @return 0 on success, non-zero if a destination name is invalid or occupied by an unmanaged entry
_link__plan_category() {
  _pc_cat="$1"
  _pc_subdir="$2"
  _duplicates=""

  if test "${_pc_cat}" != "profile.d" && test -n "${_candidate_basenames}"; then
    _duplicates="$(printf '%s' "${_candidate_basenames}" | sort | uniq -d)"
  fi

  test -n "${_candidate_files}" || return 0

  while IFS='	' read -r _p _b _f _pfx _root _seq _custom _is_root; do
    test -n "${_p}" || continue

    if test "${_pc_cat}" = "profile.d"; then
      if test "${_b}" = "load-manifest.sh"; then
        _link_name="shimmer--load-manifest.sh"
      else
        _seq_clean="${_seq#"${_seq%%[!0]*}"}"
        _seq_clean="${_seq_clean:-0}"
        _padded_seq="$(printf "%0${_pad_width}d" "${_seq_clean}")"
        if test "${_is_root}" = "1"; then
          _link_name="${_padded_seq}--${_pfx}--${_b}"
        else
          _link_name="${_padded_seq}--${_pfx}--${_p}--${_b}"
        fi
      fi
    elif test "${_custom}" = "1" && test "${_is_root}" != "1"; then
      _link_name="${_pfx}--${_p}--${_b}"
    else
      _is_dup=0
      if test -n "${_duplicates}"; then
        case "
${_duplicates}
" in
          *"
${_b}
"*)
            _is_dup=1
            _all_collisions="${_all_collisions}${_pc_cat}	${_b}	${_p}	${_root}
"
            ;;
        esac
      fi

      if test -n "${_external_basenames}"; then
        case "
${_external_basenames}
" in
          *"
${_b}
"*)
            _is_dup=1
            ;;
        esac
      fi

      if test "${_is_dup}" -eq 1; then
        _link_name="${_p}--${_b}"
      else
        _link_name="${_b}"
      fi
    fi

    case "${_link_name}" in
      "" | . | .. | */*)
        log__err "Invalid generated link name: ${_link_name}"
        return 1
        ;;
    esac
    _dest="${_pc_subdir}/${_link_name}"
    _link__check_plan_path "${_dest}" || return 1
    if { test -e "${_dest}" || test -L "${_dest}"; } &&
      ! link__is_owned "${_dest}" "${_ownership_sources}" "${_prior_links}" "${_tgt_dir}"; then
      log__err "Cannot link ${_f}: destination is occupied by an unmanaged entry: ${_dest}"
      return 1
    fi
    _plan="${_plan}${_dest}	${_f}
"
  done <<EOF
${_candidate_files}
EOF
}

# @description Rejects plans where distinct sources resolve to the same destination path.
# @arg $1 string Tab-separated dest\tsrc plan
# @return 0 on valid plan, 1 on conflict
_link__validate_plan() {
  if ! _conflicts="$(printf '%s' "${1:-}" | awk -F '\t' '
    $1 in source && source[$1] != $2 {
      printf "Conflicting sources for %s: %s and %s. Use distinct prefix= values where applicable.\n", $1, source[$1], $2
      failed = 1
    }
    { source[$1] = $2 }
    END { exit failed }
  ')"; then
    log__err "${_conflicts}"
    return 1
  fi
  return 0
}

# @description Prunes owned symlinks absent from the validated plan across target categories.
# @arg $@ string Category names
# @return 0 on success
_link__prune_stale() {
  for _ps_cat; do
    link__check_category "${_tgt_dir}" "${_ps_cat}" || return 1
    _ps_subdir="${_tgt_dir}/${_ps_cat}"
    if test -d "${_ps_subdir}"; then
      for _existing in "${_ps_subdir}"/*; do
        test -L "${_existing}" || continue
        case "
${_plan}" in
          *"
${_existing}	"*) continue ;;
        esac
        if link__is_owned "${_existing}" "${_ownership_sources}" "${_prior_links}" "${_tgt_dir}"; then
          rm -f "${_existing}" || return 1
        fi
      done
    fi
  done
}

# @description Materializes validated symlink plan entries and emits collision warnings to stderr.
# @return 0 on success
_link__install_plan() {
  while IFS='	' read -r _dest _file; do
    test -n "${_dest}" || continue
    _tgt_subdir="${_dest%/*}"
    link__check_category "${_tgt_dir}" "${_tgt_subdir##*/}" || return 1
    mkdir -p "${_tgt_subdir}" || return 1
    _rel_src="$(link__make_relative "${_tgt_subdir}" "${_file}")" || return 1
    if test -e "${_dest}" || test -L "${_dest}"; then
      if ! link__is_owned "${_dest}" "${_ownership_sources}" "${_prior_links}" "${_tgt_dir}"; then
        log__err "Destination changed since preflight: ${_dest}"
        return 1
      fi
      test "$(readlink "${_dest}")" != "${_rel_src}" || continue
      rm -f "${_dest}" || return 1
    fi
    ln -s "${_rel_src}" "${_dest}" || return 1
  done <<EOF
${_plan}
EOF

  # Emit external collision warnings first
  if test -n "${_all_external_warnings}"; then
    printf '%s' "${_all_external_warnings}" | grep -v '^[[:space:]]*$' >&2 || true
  fi

  # Emit internal collision warnings
  if test -n "${_all_collisions}"; then
    _warn_out="$(printf '%s' "${_all_collisions}" | _link__format_internal_collisions "${_src_dir}")"
    if test -n "${_warn_out}"; then
      printf '%s\n' "${_warn_out}" >&2
    fi
  fi
}

# @arg $1 string Source directory (legacy fallback or override)
# @arg $2 string Target directory
# @arg $3 string Space-separated categories
# @arg $4 string "plan" to validate without mutating links
# @return 0 on success
link__apply() (
  _src_dir="${1:-}"
  _tgt_dir="${2:-}"
  _cats="${3:-bin profile.d}"
  _plan_only="${4:-}"
  set -f
  # shellcheck disable=SC2086 # Categories are whitespace-delimited, not glob patterns.
  set -- ${_cats}
  set +f
  _link__check_plan_path "${_tgt_dir}" || return 1

  _configured_sources="$(_link__get_sources "${_src_dir}")" || {
    log__err "No sources configured. Configure a source root first: shimmer dir add <path>"
    return 1
  }
  _prior_links=""
  if command -v manifest__ownership >/dev/null 2>&1; then
    _prior_links="$(manifest__ownership "${_tgt_dir}")" || return 1
  fi
  _ownership_sources="${_configured_sources}
${LINK__PREVIOUS_SOURCES:-}"

  _pad_width="$(_link__pad_width "${_configured_sources}")"
  _all_collisions=""
  _all_external_warnings=""
  _plan=""

  # Record final destinations for all categories before changing any of them.
  for _cat; do
    link__check_category "${_tgt_dir}" "${_cat}" || return 1
    _tgt_subdir="${_tgt_dir}/${_cat}"
    _link__discover_candidates "${_cat}" || return 1
    _link__detect_external_collisions "${_cat}" "${_tgt_subdir}"
    _link__plan_category "${_cat}" "${_tgt_subdir}" || return 1
  done

  _link__validate_plan "${_plan}" || return 1
  test "${_plan_only}" != plan || return 0

  _link__prune_stale "$@" || return 1
  _link__install_plan || return 1
  return 0
)

# @description Prunes managed symlinks whose canonical targets resolve in any configured source.
# @arg $1 string Source directory (explicit override or fallback)
# @arg $2 string Target directory
# @arg $3 string Space-separated categories
# @arg $4 string "1" if $1 is an explicit override scoped to one root (default: "0")
# @return 0 on success
link__remove() (
  _src_dir="${1:-}"
  _tgt_dir="${2:-}"
  _cats="${3:-bin profile.d}"
  _explicit="${4:-0}"
  set -f
  # shellcheck disable=SC2086 # Categories are whitespace-delimited, not glob patterns.
  set -- ${_cats}
  set +f
  for _cat; do
    link__check_category "${_tgt_dir}" "${_cat}" || return 1
  done

  if test "${_explicit}" = "1" && test -n "${_src_dir}"; then
    _canon_src="$(realpath "${_src_dir}" 2>/dev/null || printf '%s' "${_src_dir}")"
    _configured_sources="${_canon_src}	50	-"
  else
    _configured_sources="$(_link__get_sources "${_src_dir}")" || return 0
  fi

  for _cat; do
    _tgt_subdir="${_tgt_dir}/${_cat}"
    test -d "${_tgt_subdir}" || continue

    for _entry in "${_tgt_subdir}"/*; do
      test -L "${_entry}" || continue
      if link__is_owned "${_entry}" "${_configured_sources}"; then
        rm -f "${_entry}"
      fi
    done
  done

  return 0
)

# @description Outputs sorted list of configured sources with sequence, prefix, and packages.
# @arg $1 string Source directory (fallback)
# @arg $2 string Space-separated categories (optional, default: bin profile.d)
# @return 0 on success, emits configured sources with inline packages to stdout
link__list() (
  _src_dir="${1:-}"
  _cats="${2:-bin profile.d}"
  set -f
  # shellcheck disable=SC2086 # Categories are whitespace-delimited, not glob patterns.
  set -- ${_cats}
  set +f

  _configured_sources="$(_link__get_sources "${_src_dir}")" || {
    printf 'No sources configured.\n'
    return 0
  }

  while IFS='	' read -r _source_root _source_seq _source_pfx _source_custom; do
    test -n "${_source_root}" || continue
    test "${_source_pfx}" = "-" && _source_pfx=""

    _pkgs=""

    if test -d "${_source_root}"; then
      for _cat; do
        if test -d "${_source_root}/${_cat}"; then
          _root_pkg="${_source_root##*/}"
          _pkgs="${_pkgs}${_root_pkg}
"
          break
        fi
      done

      for _pkg_dir in "${_source_root}"/*; do
        test -d "${_pkg_dir}" || continue
        _pkg="${_pkg_dir##*/}"
        case "${_pkg}" in
          .* | _*) continue ;;
          *)
            for _cat; do
              if test -d "${_pkg_dir}/${_cat}"; then
                _pkgs="${_pkgs}${_pkg}
"
                break
              fi
            done
            ;;
        esac
      done
    fi

    _pkg_list=""
    if test -n "${_pkgs}"; then
      _pkg_list="$(printf '%s' "${_pkgs}" | sort -u | paste -sd, -)"
    fi

    _pfx_display="${_source_pfx:--}"
    if test -n "${_pkg_list}"; then
      printf '%s (sequence=%s, prefix=%s, packages=%s)\n' "${_source_root}" "${_source_seq}" "${_pfx_display}" "${_pkg_list}"
    else
      printf '%s (sequence=%s, prefix=%s)\n' "${_source_root}" "${_source_seq}" "${_pfx_display}"
    fi
  done <<EOF
${_configured_sources}
EOF

  return 0
)
