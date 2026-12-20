#!/usr/bin/env sh
set -eu

case "${1:-}" in
  "" | --check) ;;
  *)
    printf 'Usage: %s [--check]\n' "$0" >&2
    exit 2
    ;;
esac

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
VERSION_FILE="${REPO_ROOT}/VERSION"
OUTPUT_DIR="${REPO_ROOT}/bin"
OUTPUT_BIN="${OUTPUT_DIR}/shimmer"

if ! test -f "${VERSION_FILE}"; then
  printf 'Error: VERSION file not found at %s\n' "${VERSION_FILE}" >&2
  exit 1
fi

if test "$(wc -l <"${VERSION_FILE}" | tr -d '[:space:]')" -gt 1; then
  printf 'Error: VERSION must be a single line (<CONTRACT>.<YYYYMM>.<N>)\n' >&2
  exit 1
fi

IFS= read -r SHIMMER_VERSION <"${VERSION_FILE}" || test -n "${SHIMMER_VERSION:-}"

_valid_version=1
case "${SHIMMER_VERSION}" in
  *.*.*)
    _ver_contract="${SHIMMER_VERSION%%.*}"
    _ver_rest="${SHIMMER_VERSION#*.}"
    _ver_ym="${_ver_rest%%.*}"
    _ver_seq="${_ver_rest#*.}"
    case "${_ver_seq}" in
      *.*) _valid_version=0 ;;
    esac
    case "${_ver_contract}" in
      "" | *[!0-9]* | 0[0-9]*) _valid_version=0 ;;
    esac
    case "${_ver_ym}" in
      [0-9][0-9][0-9][0-9]0[1-9] | [0-9][0-9][0-9][0-9]1[0-2]) ;;
      *) _valid_version=0 ;;
    esac
    case "${_ver_seq}" in
      "" | *[!0-9]* | 0[0-9]*) _valid_version=0 ;;
    esac
    ;;
  *)
    _valid_version=0
    ;;
esac

if test "${_valid_version}" -ne 1; then
  printf 'Error: invalid VERSION "%s" (expected <CONTRACT>.<YYYYMM>.<N>)\n' "${SHIMMER_VERSION}" >&2
  exit 1
fi

if test "${1:-}" = --check; then
  TMP_BIN="$(mktemp "${TMPDIR:-/tmp}/shimmer-check.XXXXXX")"
else
  mkdir -p "${OUTPUT_DIR}"
  TMP_BIN="$(mktemp "${OUTPUT_DIR}/.shimmer.tmp.XXXXXX")"
fi
trap 'rm -f "${TMP_BIN}"' EXIT INT TERM HUP

cat <<HEADER_EOF >"${TMP_BIN}"
#!/usr/bin/env sh
# shellcheck disable=SC2034,SC2004,SC2016
set -eu

readonly SHIMMER_VERSION='${SHIMMER_VERSION}'

# shimmer - Standalone POSIX Shim and Symlink Manager
# Bundled by scripts/build.sh

HEADER_EOF

# Concatenate library modules
for mod in log lock source refactor opts link manifest profile_load main; do
  mod_path="${REPO_ROOT}/lib/${mod}.sh"
  if test -f "${mod_path}"; then
    awk '
      /^# shellcheck/ { next }
      !started && /^[[:space:]]*$/ { next }
      { started = 1; print }
    ' "${mod_path}" >>"${TMP_BIN}"
    printf '\n' >>"${TMP_BIN}"
  else
    printf 'Error: module %s not found\n' "${mod_path}" >&2
    rm -f "${TMP_BIN}"
    exit 1
  fi
done

cat <<'ENTRYPOINT_EOF' >>"${TMP_BIN}"
main "$@"
ENTRYPOINT_EOF

chmod 0755 "${TMP_BIN}"
if test "${1:-}" = --check; then
  if test -x "${OUTPUT_BIN}" && cmp -s "${TMP_BIN}" "${OUTPUT_BIN}"; then
    exit 0
  fi
  printf 'Error: bin/shimmer is stale; run mise run build and include the rebuilt executable.\n' >&2
  exit 1
fi
mv -f "${TMP_BIN}" "${OUTPUT_BIN}"
printf 'Successfully built %s\n' "${OUTPUT_BIN}"
