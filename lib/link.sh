# shellcheck shell=sh

# @name link
# @brief Relative symlink management and collision resolution module for shimmer.
# @description Discovers package subdirectories, detects internal and external
# collisions, and creates relative symlinks according to namespacing rules.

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

# @description Resolves all source roots with attributes (source, seq, prefix) for processing.
# If sources are configured in sources.list, returns them.
# Otherwise, if $1 (legacy source_dir) is provided, uses it as a single source with seq 50 and no prefix.
# @arg $1 string Fallback source directory
# @return 0 on success, emits tab-separated: path\tsequence\tprefix to stdout
_link__get_sources() {
  _fallback_src="${1:-}"

  # Read active sources from sources.list if available
  if command -v source__read >/dev/null 2>&1; then
    source__read ""
    if test -n "${SOURCE__ACTIVE_SOURCES}"; then
      printf '%s' "${SOURCE__ACTIVE_SOURCES}" | sort -t'	' -k2,2n
      return 0
    fi
  fi

  # Fallback to single directory if provided
  if test -n "${_fallback_src}"; then
    printf '%s	50	-\n' "${_fallback_src}"
    return 0
  fi

  return 1
}

# @description Applies relative symlinks for all packages and categories across all sources.
# @arg $1 string Source directory (legacy fallback or override)
# @arg $2 string Target directory
# @arg $3 string Space-separated categories
# @return 0 on success
link__apply() {
  _src_dir="${1:-}"
  _tgt_dir="${2:-}"
  _cats="${3:-bin profile.d}"

  _configured_sources="$(_link__get_sources "${_src_dir}")" || {
    log__err "No sources configured. Configure a source root first: shimmer dir add <path>"
    return 1
  }

  _all_collisions=""
  _all_external_warnings=""

  for _cat in ${_cats}; do
    _candidate_files=""
    _candidate_basenames=""

    # Iterate over sources in sequence order
    while IFS='	' read -r _source_root _source_seq _source_pfx _source_custom; do
      test -n "${_source_root}" || continue
      test "${_source_pfx}" = "-" && _source_pfx=""

      if test ! -d "${_source_root}"; then
        log__warn "Source directory does not exist or is unmounted: ${_source_root}"
        continue
      fi

      _pfx_field="${_source_pfx:--}"

      # Check root-level category directory (self-package)
      if test -d "${_source_root}/${_cat}"; then
        _root_pkg="${_source_root##*/}"
        for _file in "${_source_root}/${_cat}"/*; do
          test -e "${_file}" || continue
          _bname="${_file##*/}"
          _candidate_files="${_candidate_files}${_root_pkg}	${_bname}	${_file}	${_pfx_field}	${_source_root}
"
          _candidate_basenames="${_candidate_basenames}${_bname}
"
        done
      fi

      for _pkg_dir in "${_source_root}"/*; do
        test -d "${_pkg_dir}" || continue
        _pkg="${_pkg_dir##*/}"
        case "${_pkg}" in
          .* | _*) continue ;;
        esac

        _cat_dir="${_pkg_dir}/${_cat}"
        test -d "${_cat_dir}" || continue

        for _file in "${_cat_dir}"/*; do
          test -e "${_file}" || continue
          _bname="${_file##*/}"
          _candidate_files="${_candidate_files}${_pkg}	${_bname}	${_file}	${_pfx_field}	${_source_root}
"
          _candidate_basenames="${_candidate_basenames}${_bname}
"
        done
      done
    done <<EOF
${_configured_sources}
EOF

    test -n "${_candidate_files}" || continue

    _tgt_subdir="${_tgt_dir}/${_cat}"
    test -d "${_tgt_subdir}" || mkdir -p "${_tgt_subdir}"

    _duplicates=""
    if test "${_cat}" != "profile.d" && test -n "${_candidate_basenames}"; then
      _duplicates="$(printf '%s' "${_candidate_basenames}" | sort | uniq -d)"
    fi

    # Remove any pre-existing bare links for duplicated basenames
    if test "${_cat}" != "profile.d" && test -n "${_duplicates}"; then
      for _dup_b in ${_duplicates}; do
        _bare_link="${_tgt_subdir}/${_dup_b}"
        if test -L "${_bare_link}"; then
          _bare_tgt="$(realpath "${_bare_link}" 2>/dev/null || readlink "${_bare_link}" 2>/dev/null || true)"
          _is_cand=0
          while IFS='	' read -r _p _b _f _pfx _root; do
            if test "${_bare_tgt}" = "${_f}"; then
              _is_cand=1
              break
            fi
          done <<EOF
${_candidate_files}
EOF
          if test "${_is_cand}" -eq 1; then
            rm -f "${_bare_link}"
          fi
        fi
      done
    fi

    _ext_collisions=""
    _external_basenames=""
    if test "${_cat}" != "profile.d"; then
      _old_ifs="${IFS}"
      IFS='	'
      while read -r _p _b _f _pfx _root; do
        test -n "${_p}" || continue
        test "${_pfx}" = "-" && _pfx=""
        _dest="${_tgt_subdir}/${_b}"
        _is_ext=0
        if test -e "${_dest}" || test -L "${_dest}"; then
          if test -L "${_dest}"; then
            _resolved_tgt="$(realpath "${_dest}" 2>/dev/null || readlink "${_dest}" 2>/dev/null || true)"
            _is_known_src=0
            while IFS='	' read -r _s_root _s_seq _s_pfx _s_custom; do
              case "${_resolved_tgt}" in
                "${_s_root}"/*)
                  _is_known_src=1
                  break
                  ;;
              esac
            done <<SEOF
${_configured_sources}
SEOF
            test "${_is_known_src}" -eq 0 && _is_ext=1
          else
            _is_ext=1
          fi
        fi

        if test "${_is_ext}" -eq 1; then
          _ext_collisions="${_ext_collisions}${_b}	${_p}
"
        fi
      done <<EOF
${_candidate_files}
EOF
      IFS="${_old_ifs}"

      if test -n "${_ext_collisions}"; then
        _external_basenames="$(printf '%s' "${_ext_collisions}" | awk -F'\t' '{print $1}' | sort -u)"
        _ext_warn="$(printf '%s' "${_ext_collisions}" | _link__format_external_warnings "${_cat}" "${_tgt_dir}" "${_src_dir}")"
        _all_external_warnings="${_all_external_warnings}${_ext_warn}
"
      fi
    fi

    # Prune orphaned links in target that point to missing/deleted files or removed sources
    for _existing in "${_tgt_subdir}"/*; do
      test -L "${_existing}" || continue
      _dest_target="$(realpath "${_existing}" 2>/dev/null || readlink "${_existing}" 2>/dev/null || true)"
      # If link points into a known source that was removed or file no longer in candidate_files
      _is_candidate=0
      while IFS='	' read -r _p _b _f _pfx _root; do
        test -n "${_f}" || continue
        if test "${_dest_target}" = "${_f}"; then
          _is_candidate=1
          break
        fi
      done <<EOF
${_candidate_files}
EOF
      if test "${_is_candidate}" -eq 0; then
        _should_prune=0
        if test ! -e "${_existing}" || test ! -e "${_dest_target}"; then
          _should_prune=1
        else
          # Check if link points into any currently configured source
          while IFS='	' read -r _s_root _s_seq _s_pfx _s_custom; do
            test -n "${_s_root}" || continue
            case "${_dest_target}" in
              "${_s_root}"/*)
                _should_prune=1
                break
                ;;
            esac
          done <<SEOF
${_configured_sources}
SEOF
          # Check if link was previously recorded in manifest.tsv
          _m_file="${SHIMMER_MANIFEST_DIR:-${CMD__STATE_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}}/shimmer}/manifest.tsv"
          if test "${_should_prune}" -eq 0 && test -f "${_m_file}"; then
            _rel_check="${_cat}/${_existing##*/}"
            if grep -Fq "	${_dest_target}	" "${_m_file}" 2>/dev/null || grep -Fq "	${_rel_check}" "${_m_file}" 2>/dev/null; then
              _should_prune=1
            fi
          fi
        fi

        if test "${_should_prune}" -eq 1; then
          rm -f "${_existing}"
        fi
      fi
    done

    while IFS='	' read -r _p _b _f _pfx _root; do
      test -n "${_p}" || continue
      test "${_pfx}" = "-" && _pfx=""

      if test -n "${_pfx}"; then
        # When source has prefix/as, use as--bname or as--pkg--bname (if root pkg, omit pkg)
        if test "${_p}" = "${_root##*/}"; then
          _link_name="${_pfx}--${_b}"
        else
          _link_name="${_pfx}--${_p}--${_b}"
        fi
      elif test "${_cat}" = "profile.d"; then
        _link_name="${_p}--${_b}"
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
              _all_collisions="${_all_collisions}${_cat}	${_b}	${_p}	${_root}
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

      _rel_src="$(link__make_relative "${_tgt_subdir}" "${_f}")"
      ln -sf "${_rel_src}" "${_tgt_subdir}/${_link_name}"
    done <<EOF
${_candidate_files}
EOF
  done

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

  return 0
}

# @description Prunes managed symlinks whose canonical targets resolve in any configured source.
# @arg $1 string Source directory (fallback)
# @arg $2 string Target directory
# @arg $3 string Space-separated categories
# @return 0 on success
link__remove() {
  _src_dir="${1:-}"
  _tgt_dir="${2:-}"
  _cats="${3:-bin profile.d}"

  if test -n "${_src_dir}"; then
    _canon_src="$(realpath "${_src_dir}" 2>/dev/null || printf '%s' "${_src_dir}")"
    _configured_sources="${_canon_src}	50	-"
  else
    _configured_sources="$(_link__get_sources "${_src_dir}")" || return 0
  fi

  for _cat in ${_cats}; do
    _tgt_subdir="${_tgt_dir}/${_cat}"
    test -d "${_tgt_subdir}" || continue

    for _entry in "${_tgt_subdir}"/*; do
      test -L "${_entry}" || continue
      _dest_target="$(realpath "${_entry}" 2>/dev/null || readlink "${_entry}" 2>/dev/null || true)"

      _is_owned=0
      while IFS='	' read -r _s_root _s_seq _s_pfx _s_custom; do
        test -n "${_s_root}" || continue
        case "${_dest_target}" in
          "${_s_root}"/*)
            _is_owned=1
            break
            ;;
        esac
      done <<EOF
${_configured_sources}
EOF

      if test "${_is_owned}" -eq 1; then
        rm -f "${_entry}"
      fi
    done
  done

  return 0
}

# @description Outputs sorted list of configured sources with sequence, prefix, and packages.
# @arg $1 string Source directory (fallback)
# @arg $2 string Space-separated categories (optional, default: bin profile.d)
# @return 0 on success, emits configured sources with inline packages to stdout
link__list() {
  _src_dir="${1:-}"
  _cats="${2:-bin profile.d}"

  _configured_sources="$(_link__get_sources "${_src_dir}")" || {
    printf 'No sources configured.\n'
    return 0
  }

  while IFS='	' read -r _source_root _source_seq _source_pfx _source_custom; do
    test -n "${_source_root}" || continue
    test "${_source_pfx}" = "-" && _source_pfx=""

    _pkgs=""

    if test -d "${_source_root}"; then
      for _cat in ${_cats}; do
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
            for _cat in ${_cats}; do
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
}
