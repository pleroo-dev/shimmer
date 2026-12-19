# shellcheck shell=sh disable=SC2034

# @name refactor
# @brief Non-invasive source refactoring overlay module for shimmer.
# @description Builds declarative relative symlink overlays under
# ${XDG_CONFIG_HOME}/shimmer/refactor/<as>/, supporting --as naming,
# file and directory category ingestion, and inline FILE:alias renaming.

# @description Parses items for a category (bin or profile.d), handling
# comma separation, direct directory expansion, and FILE:alias inline renaming.
# @arg $1 string Raw argument payload (e.g., "file1,file2", "dir", "f:alias")
# @return 0 on success, emits tab-delimited target_path\tlink_name per line to stdout
refactor__parse_items() {
  _payload="$1"
  test -n "${_payload}" || return 0

  _cur="${_payload}"
  while test -n "${_cur}"; do
    case "${_cur}" in
      *,*)
        _token="${_cur%%,*}"
        _cur="${_cur#*,}"
        ;;
      *)
        _token="${_cur}"
        _cur=""
        ;;
    esac

    # Trim leading/trailing whitespace
    _token="${_token#"${_token%%[![:space:]]*}"}"
    _token="${_token%"${_token##*[![:space:]]}"}"
    test -n "${_token}" || continue

    _item_path=""
    _item_alias=""
    case "${_token}" in
      *:*)
        _item_path="${_token%%:*}"
        _item_alias="${_token#*:}"
        ;;
      *)
        _item_path="${_token}"
        _item_alias=""
        ;;
    esac

    # Handle tilde expansion
    case "${_item_path}" in
      "~") _item_path="${HOME}" ;;
      '~'/*) _item_path="${HOME}/${_item_path#'~'/}" ;;
    esac

    # Resolve canonical path
    if test -e "${_item_path}"; then
      _canonical="$(cd "$(dirname "${_item_path}")" 2>/dev/null && pwd -P)/$(basename "${_item_path}")"
    else
      log__err "Target path does not exist: ${_item_path}"
      return 1
    fi

    if test -d "${_canonical}"; then
      # Directory expansion: iterate over all non-hidden regular files
      for _subfile in "${_canonical}"/*; do
        if test -f "${_subfile}"; then
          _bname="$(basename "${_subfile}")"
          printf '%s\t%s\n' "${_subfile}" "${_bname}"
        fi
      done
    elif test -f "${_canonical}"; then
      _link_name="${_item_alias}"
      if test -z "${_link_name}"; then
        _link_name="$(basename "${_canonical}")"
      fi
      printf '%s\t%s\n' "${_canonical}" "${_link_name}"
    else
      log__err "Target is neither a regular file nor a directory: ${_canonical}"
      return 1
    fi
  done
  return 0
}

# @description Creates a relative symlink overlay tree under ${XDG_CONFIG_HOME}/shimmer/refactor/<as>/.
# @arg $1 string Namespace / identity name (<as>)
# @arg $2 string Bin items payload (comma-separated or multiple, optional)
# @arg $3 string Profile items payload (comma-separated or multiple, optional)
# @arg $4 string Optional staging directory at the same depth as the final overlay
# @return 0 on success, non-zero on error
refactor__create_overlay() {
  _as_name="$1"
  _bin_payload="${2:-}"
  _profile_payload="${3:-}"

  if test -z "${_as_name}"; then
    log__err "Namespace --as is required for refactor overlay"
    return 1
  fi

  if test -z "${_bin_payload}" && test -z "${_profile_payload}"; then
    log__err "At least one of --bin or --profile must be specified for refactor"
    return 1
  fi

  _config_dir="${XDG_CONFIG_HOME:-${HOME}/.config}/shimmer"
  _overlay_dir="${4:-${_config_dir}/refactor/${_as_name}}"

  # Parse bin items if specified
  _bin_items=""
  if test -n "${_bin_payload}"; then
    _bin_items="$(refactor__parse_items "${_bin_payload}")" || return 1
  fi

  # Parse profile items if specified
  _profile_items=""
  if test -n "${_profile_payload}"; then
    _profile_items="$(refactor__parse_items "${_profile_payload}")" || return 1
  fi

  # Create overlay category directories
  if test -n "${_bin_payload}"; then
    _bin_dir="${_overlay_dir}/bin"
    _refactor__reset_category "${_bin_dir}" || return 1

    printf '%s\n' "${_bin_items}" | while IFS="$(printf '\t')" read -r _target _link; do
      test -n "${_target}" || continue
      test -n "${_link}" || continue
      _refactor__check_link_name "${_link}" || exit 1

      # Warn if binary lacks executable bits
      if ! test -x "${_target}"; then
        log__warn "Binary target is not executable: ${_target}"
      fi

      # Compute relative path from bin dir to target
      _rel_path="$(link__make_relative "${_bin_dir}" "${_target}")"
      _refactor__install_link "${_rel_path}" "${_bin_dir}/${_link}" || exit 1
    done || return 1
  fi

  if test -n "${_profile_payload}"; then
    _profile_dir="${_overlay_dir}/profile.d"
    _refactor__reset_category "${_profile_dir}" || return 1

    printf '%s\n' "${_profile_items}" | while IFS="$(printf '\t')" read -r _target _link; do
      test -n "${_target}" || continue
      test -n "${_link}" || continue
      _refactor__check_link_name "${_link}" || exit 1

      # Compute relative path from profile.d dir to target
      _rel_path="$(link__make_relative "${_profile_dir}" "${_target}")"
      _refactor__install_link "${_rel_path}" "${_profile_dir}/${_link}" || exit 1
    done || return 1
  fi

  printf '%s\n' "${_overlay_dir}"
  return 0
}

_refactor__check_link_name() {
  case "$1" in
    . | .. | */*)
      log__err "Invalid overlay link name: $1"
      return 1
      ;;
  esac
}

_refactor__install_link() {
  if test -e "$2" || test -L "$2"; then
    log__err "Overlay destination already exists: $2"
    return 1
  fi
  ln -s "$1" "$2"
}

_refactor__reset_category() {
  _link__check_category "${1%/*}" "${1##*/}" || return 1
  mkdir -p "$1" || return 1
  for _refactor_old in "$1"/*; do
    test -L "${_refactor_old}" || continue
    rm -f "${_refactor_old}" || return 1
  done
}
