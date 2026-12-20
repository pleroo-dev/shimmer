# shellcheck shell=sh disable=SC2034

# @name main
# @brief Main execution entrypoint and operational dispatcher for shimmer.
# @description Coordinates option parsing, concurrency locking, command dispatch
# (apply, remove, cksum, list, dir add/rm, refactor), and manifest compilation.

# @description Locks both registry candidates before any fallback selection.
_main__lock_resources() {
  if ! { _config="$(link__canonical_dir "${XDG_CONFIG_HOME:-${HOME}/.config}/shimmer")" &&
    _state="$(link__canonical_dir "${CMD__STATE_DIR}/shimmer")" &&
    _manifest="$(link__canonical_dir "${SHIMMER_MANIFEST_DIR:-${_state}}")"; }; then
    log__err "Cannot resolve registry or manifest directory."
    return 1
  fi
  SHIMMER_MANIFEST_DIR="${_manifest}"
  _config_registry="${_config}/sources.list"
  _state_registry="${_state}/sources.list"
  for _registry in "${_config_registry}" "${_state_registry}"; do
    if test -L "${_registry}"; then
      _canonical_registry="$(realpath "${_registry}")" || return 1
      lock__acquire "${_canonical_registry}" || return 1
    fi
  done
  lock__acquire "${CMD__TARGET_DIR}" &&
    lock__acquire "${_config_registry}" || return 1
  if test "${_state}" != "${_config}"; then
    lock__acquire "${_state_registry}" || return 1
  fi
  if test "${CMD__MODE}" = refactor; then
    case "${CMD__REFACTOR_AS}" in
      "" | . | .. | */*)
        log__err "Invalid overlay namespace: ${CMD__REFACTOR_AS}"
        return 1
        ;;
    esac
    _overlay_parent="$(link__canonical_dir "${_config}/refactor")" || return 1
    lock__acquire "${_overlay_parent}/${CMD__REFACTOR_AS}" || return 1
  fi
  lock__acquire "${_manifest}/manifest.tsv"
}

_main__cleanup() {
  test -z "${MAIN__REGISTRY_STAGE:-}" || rm -f "${MAIN__REGISTRY_STAGE}"
  test -z "${LINK__OVERLAY_STAGE:-}" || rm -rf "${LINK__OVERLAY_STAGE}"
  lock__release
}

_main__stage_registry() {
  MAIN__REGISTRY="$(source__file_path)" || return 1
  if test -e "${MAIN__REGISTRY}" && ! test -f "${MAIN__REGISTRY}"; then
    log__err "Not a regular source registry: ${MAIN__REGISTRY}"
    return 1
  fi
  MAIN__REGISTRY_STAGE="$(mktemp "${MAIN__REGISTRY}.stage.XXXXXX")" || return 1
  if test -f "${MAIN__REGISTRY}"; then
    cat "${MAIN__REGISTRY}" >"${MAIN__REGISTRY_STAGE}" || return 1
  fi
}

_main__preflight_registry() {
  SOURCE__READ_OVERRIDE="${MAIN__REGISTRY_STAGE}" \
    link__apply "${CMD__SOURCE_DIR}" "${CMD__TARGET_DIR}" "${CMD__CATEGORIES}" plan
}

_main__commit_registry() {
  if test -f "${MAIN__REGISTRY}" && cmp -s "${MAIN__REGISTRY_STAGE}" "${MAIN__REGISTRY}"; then
    return 0
  fi
  if ! test -f "${MAIN__REGISTRY}" && ! test -s "${MAIN__REGISTRY_STAGE}"; then
    return 0
  fi
  mv -f "${MAIN__REGISTRY_STAGE}" "${MAIN__REGISTRY}"
}

_main__prepare_overlay() {
  LINK__OVERLAY_DIR="${_overlay_parent}/${CMD__REFACTOR_AS}"
  if test -L "${LINK__OVERLAY_DIR}" || { test -e "${LINK__OVERLAY_DIR}" && ! test -d "${LINK__OVERLAY_DIR}"; }; then
    log__err "Invalid overlay directory: ${LINK__OVERLAY_DIR}"
    return 1
  fi
  LINK__OVERLAY_STAGE="$(mktemp -d "${_overlay_parent}/.overlay-stage.XXXXXX")" || return 1
  if test -d "${LINK__OVERLAY_DIR}"; then
    cp -RP "${LINK__OVERLAY_DIR}/." "${LINK__OVERLAY_STAGE}" || return 1
  fi
  refactor__create_overlay "${CMD__REFACTOR_AS}" "${CMD__REFACTOR_BIN}" \
    "${CMD__REFACTOR_PROFILE}" "${LINK__OVERLAY_STAGE}" >/dev/null
}

_main__commit_overlay() {
  _overlay_backup=""
  if test -d "${LINK__OVERLAY_DIR}"; then
    _overlay_backup="$(mktemp -d "${_overlay_parent}/.overlay-backup.XXXXXX")" || return 1
    if ! mv "${LINK__OVERLAY_DIR}" "${_overlay_backup}/previous"; then
      rmdir "${_overlay_backup}"
      return 1
    fi
  fi
  if ! mv "${LINK__OVERLAY_STAGE}" "${LINK__OVERLAY_DIR}"; then
    if test -n "${_overlay_backup}"; then
      if mv "${_overlay_backup}/previous" "${LINK__OVERLAY_DIR}"; then
        rmdir "${_overlay_backup}"
      else
        log__err "Previous overlay retained at ${_overlay_backup}/previous."
      fi
    fi
    return 1
  fi
  test -z "${_overlay_backup}" || rm -rf "${_overlay_backup}"
  unset LINK__OVERLAY_DIR LINK__OVERLAY_STAGE
}

# @description Primary entrypoint function dispatching shimmer actions.
# @arg $@ Arguments passed from command line
# @return Exit code of the executed operation
main() {
  MAIN__REGISTRY_STAGE=""
  LINK__OVERLAY_DIR=""
  LINK__OVERLAY_STAGE=""
  LINK__PREVIOUS_SOURCES=""
  SOURCE__READ_OVERRIDE=""
  opts__normalize "$@" || exit $?

  # Read-only list and profile-load modes return immediately without locking
  case "${CMD__MODE}" in
    list)
      link__list "${CMD__SOURCE_DIR}" "${CMD__CATEGORIES}"
      return 0
      ;;
    profile-load)
      if profile_load__run "${CMD__STATE_DIR}" "${CMD__PROFILE_FILTERS}"; then
        return 0
      else
        return $?
      fi
      ;;
    dir)
      if test "${CMD__DIR_ACTION}" = "list"; then
        source__list
        return 0
      fi
      ;;
  esac

  if ! _canonical_target="$(link__canonical_dir "${CMD__TARGET_DIR}")"; then
    log__err "Cannot resolve target directory: ${CMD__TARGET_DIR}"
    return 1
  fi
  CMD__TARGET_DIR="${_canonical_target}"

  trap '_main__cleanup' EXIT
  trap 'exit 1' INT TERM HUP
  _main__lock_resources || exit 1

  case "${CMD__MODE}" in
    dir)
      _main__stage_registry || exit 1
      case "${CMD__DIR_ACTION}" in
        add)
          eval 'source__add "${MAIN__REGISTRY_STAGE}" '"${CMD__DIR_REST}" || exit $?
          ;;
        remove)
          source__read "" || exit 1
          LINK__PREVIOUS_SOURCES="${SOURCE__ACTIVE_SOURCES}"
          eval 'source__remove "${MAIN__REGISTRY_STAGE}" '"${CMD__DIR_REST}" || exit $?
          ;;
      esac
      _main__preflight_registry && _main__commit_registry || exit 1
      # After dir add or dir rm, immediately reconcile symlinks and manifest
      CMD__MODE="apply"
      ;;
    refactor)
      _main__stage_registry && _main__prepare_overlay || exit 1
      source__add "${MAIN__REGISTRY_STAGE}" "path=${LINK__OVERLAY_DIR}" "as=${CMD__REFACTOR_AS}" || exit $?
      _main__preflight_registry || exit 1
      _main__commit_overlay && _main__commit_registry || exit 1
      CMD__MODE="apply"
      ;;
  esac

  case "${CMD__MODE}" in
    remove)
      link__remove "${CMD__SOURCE_DIR}" "${CMD__TARGET_DIR}" "${CMD__CATEGORIES}" "${CMD__SOURCE_DIR_EXPLICIT}"
      manifest__compile "${CMD__TARGET_DIR}" "${CMD__SOURCE_DIR}" "${CMD__STATE_DIR}" "${CMD__MAX_CKSUM}"
      ;;
    cksum | snapshot)
      manifest__compile "${CMD__TARGET_DIR}" "${CMD__SOURCE_DIR}" "${CMD__STATE_DIR}" "${CMD__MAX_CKSUM}"
      ;;
    apply | *)
      link__apply "${CMD__SOURCE_DIR}" "${CMD__TARGET_DIR}" "${CMD__CATEGORIES}"
      manifest__compile "${CMD__TARGET_DIR}" "${CMD__SOURCE_DIR}" "${CMD__STATE_DIR}" "${CMD__MAX_CKSUM}"
      ;;
  esac
}
