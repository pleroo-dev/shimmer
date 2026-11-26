#!/usr/bin/env sh
set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
OUTPUT_DIR="${REPO_ROOT}/bin"
OUTPUT_BIN="${OUTPUT_DIR}/shimmer"

mkdir -p "${OUTPUT_DIR}"

cat <<'HEADER_EOF' >"${OUTPUT_BIN}"
#!/usr/bin/env sh
# shellcheck disable=SC2034,SC2004
set -eu

# shimmer - Standalone POSIX Shim and Symlink Manager
# Bundled by scripts/build.sh

HEADER_EOF

# Concatenate library modules
for mod in log lock source refactor opts link manifest; do
  mod_path="${REPO_ROOT}/lib/${mod}.sh"
  if test -f "${mod_path}"; then
    grep -Ev '^# shellcheck' "${mod_path}" >>"${OUTPUT_BIN}"
    printf '\n' >>"${OUTPUT_BIN}"
  else
    printf 'Error: module %s not found\n' "${mod_path}" >&2
    exit 1
  fi
done

cat <<'ENTRYPOINT_EOF' >>"${OUTPUT_BIN}"

# Main execution entrypoint
main() {
  opts__normalize "$@" || exit $?

  case "${CMD__MODE}" in
    dir)
      case "${CMD__DIR_ACTION}" in
        add)
          # shellcheck disable=SC2086
          source__add "" ${CMD__DIR_ARGS} || exit $?
          ;;
        remove)
          # First prune links owned by the removed source(s)
          for _rm_arg in ${CMD__DIR_ARGS}; do
            link__remove "${_rm_arg}" "${CMD__TARGET_DIR}" "${CMD__CATEGORIES}"
          done
          # Then remove from sources.list
          # shellcheck disable=SC2086
          source__remove "" ${CMD__DIR_ARGS} || exit $?
          ;;
        list | *)
          source__list
          return 0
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
    list)
      link__list "${CMD__SOURCE_DIR}" "${CMD__CATEGORIES}"
      return 0
      ;;
  esac

  lock__acquire "${CMD__STATE_DIR}" "${CMD__TARGET_DIR}" || exit 1
  trap 'lock__release' EXIT INT TERM HUP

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

main "$@"
ENTRYPOINT_EOF

if command -v shfmt >/dev/null 2>&1; then
  shfmt -ln posix -i 2 -ci -w "${OUTPUT_BIN}"
fi

chmod +x "${OUTPUT_BIN}"
printf 'Successfully built %s\n' "${OUTPUT_BIN}"
