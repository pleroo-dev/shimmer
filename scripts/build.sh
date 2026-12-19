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
OUTPUT_DIR="${REPO_ROOT}/bin"
OUTPUT_BIN="${OUTPUT_DIR}/shimmer"

mkdir -p "${OUTPUT_DIR}"
TMP_BIN="$(mktemp "${OUTPUT_DIR}/.shimmer.tmp.XXXXXX")"
trap 'rm -f "${TMP_BIN}"' EXIT INT TERM HUP

cat <<'HEADER_EOF' >"${TMP_BIN}"
#!/usr/bin/env sh
# shellcheck disable=SC2034,SC2004
set -eu

# shimmer - Standalone POSIX Shim and Symlink Manager
# Bundled by scripts/build.sh

HEADER_EOF

# Concatenate library modules
for mod in log lock source refactor opts link manifest main; do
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
