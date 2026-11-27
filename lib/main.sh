# shellcheck shell=sh disable=SC2034

# @name main
# @brief Main execution entrypoint and operational dispatcher for shimmer.
# @description Coordinates option parsing, concurrency locking, command dispatch
# (apply, remove, cksum, list, dir add/rm, refactor), and manifest compilation.

# @description Primary entrypoint function dispatching shimmer actions.
# @arg $@ Arguments passed from command line
# @return Exit code of the executed operation
main() {
  opts__normalize "$@" || exit $?

  # Read-only list modes can return immediately without locking
  case "${CMD__MODE}" in
    list)
      link__list "${CMD__SOURCE_DIR}" "${CMD__CATEGORIES}"
      return 0
      ;;
    dir)
      if test "${CMD__DIR_ACTION}" = "list"; then
        source__list
        return 0
      fi
      ;;
  esac

  # Acquire lock for all mutations (apply, remove, cksum, dir add, dir rm, refactor)
  lock__acquire "${CMD__STATE_DIR}" "${CMD__TARGET_DIR}" || exit 1
  trap 'lock__release' EXIT INT TERM HUP

  case "${CMD__MODE}" in
    dir)
      case "${CMD__DIR_ACTION}" in
        add)
          eval "source__add \"\" ${CMD__DIR_REST}" || exit $?
          ;;
        remove)
          # First prune links owned by the removed source(s)
          eval "set -- ${CMD__DIR_REST}"
          for _rm_arg in "$@"; do
            link__remove "${_rm_arg}" "${CMD__TARGET_DIR}" "${CMD__CATEGORIES}"
          done
          # Then remove from sources.list
          eval "source__remove \"\" ${CMD__DIR_REST}" || exit $?
          ;;
      esac
      # After dir add or dir rm, immediately reconcile symlinks and manifest
      CMD__MODE="apply"
      ;;
    refactor)
      _overlay_path="$(refactor__create_overlay "${CMD__REFACTOR_AS}" "${CMD__REFACTOR_BIN}" "${CMD__REFACTOR_PROFILE}")" || exit $?
      source__add "" "path=${_overlay_path}" "as=${CMD__REFACTOR_AS}" || exit $?
      CMD__MODE="apply"
      ;;
  esac

  case "${CMD__MODE}" in
    remove)
      link__remove "${CMD__SOURCE_DIR}" "${CMD__TARGET_DIR}" "${CMD__CATEGORIES}"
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
