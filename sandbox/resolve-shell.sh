#!/usr/bin/env sh
set -eu

MANIFEST="${SHIMMER_SHELL_MANIFEST:-/opt/shvr/manifest.txt}"
LIST_MODE=0

usage() {
  cat <<'EOF'
Usage: resolve-shell.sh [--manifest <path>] [--list | <family> [version]]

Resolve a shell binary path from an alganet/shell-versions manifest.
When version is omitted or "latest", the newest installed release in <family>
is returned. Otherwise <version> is matched as a literal prefix.
EOF
}

list_shells() {
  # BusyBox accepts -V globally, but not as a key modifier.
  awk -F/ '
    $0 ~ /^\/opt\/[^_]+_[^\/]+\/bin\/[^\/]+$/ {
      entry = $3
      idx = index(entry, "_")
      if (idx > 1) {
        fam = substr(entry, 1, idx - 1)
        ver = substr(entry, idx + 1)
        print fam "\t" ver "\t" $0
      }
    }
  ' "${MANIFEST}" | sort -V -t '	' -k1,1 -k2,2 | awk -F '\t' '
    $1 != prev {
      if (prev != "") printf "\n"
      printf "%s:", $1
      prev = $1
    }
    { printf " %s", $2 }
    END { if (prev != "") printf "\n" }
  '
}

while test $# -gt 0; do
  case "$1" in
    --manifest=*)
      MANIFEST="${1#*=}"
      shift
      ;;
    --manifest)
      if test $# -lt 2; then
        printf 'Error: --manifest requires a path\n' >&2
        exit 1
      fi
      MANIFEST="$2"
      shift 2
      ;;
    --list)
      LIST_MODE=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    --)
      shift
      break
      ;;
    -*)
      printf 'Error: unknown option: %s\n' "$1" >&2
      usage >&2
      exit 1
      ;;
    *)
      break
      ;;
  esac
done

if test ! -f "${MANIFEST}"; then
  printf 'Error: shell manifest not found: %s\n' "${MANIFEST}" >&2
  exit 1
fi

if test "${LIST_MODE}" -eq 1; then
  list_shells
  exit 0
fi

if test $# -lt 1; then
  printf 'Error: shell family is required\n' >&2
  usage >&2
  exit 1
fi

FAMILY="$1"
VERSION="${2:-latest}"

case "${FAMILY}" in
  "" | *[!a-zA-Z0-9_-]*)
    printf 'Error: invalid shell family: %s\n' "${FAMILY}" >&2
    exit 1
    ;;
esac

if test "${VERSION}" = "latest"; then
  PREFIX="/opt/${FAMILY}_"
else
  PREFIX="/opt/${FAMILY}_${VERSION}"
fi

MATCHES="$(awk -v prefix="${PREFIX}" '
  index($0, prefix) == 1 && $0 ~ /^\/opt\/[^_]+_[^\/]+\/bin\/[^\/]+$/ { print }
' "${MANIFEST}" | sort -V)"

if test -z "${MATCHES}"; then
  printf 'Error: no shell matched family="%s" version="%s" in %s\n' \
    "${FAMILY}" "${VERSION}" "${MANIFEST}" >&2
  FAM_MATCHES="$(awk -v prefix="/opt/${FAMILY}_" '
    index($0, prefix) == 1 && $0 ~ /^\/opt\/[^_]+_[^\/]+\/bin\/[^\/]+$/ { print }
  ' "${MANIFEST}" | sort -V)"
  if test -n "${FAM_MATCHES}"; then
    printf 'Available %s entries:\n%s\n' "${FAMILY}" "${FAM_MATCHES}" >&2
  else
    printf 'Available families:\n' >&2
    list_shells >&2
  fi
  exit 1
fi

printf '%s\n' "${MATCHES}" | tail -n 1
