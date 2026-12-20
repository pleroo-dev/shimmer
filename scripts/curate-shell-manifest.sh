#!/bin/sh
set -eu

MANIFEST="${1:-/opt/shvr/manifest.txt}"
LIMIT="${2:-6}"

if test ! -f "${MANIFEST}"; then
  printf 'Error: manifest not found at %s\n' "${MANIFEST}" >&2
  exit 1
fi

ORIG="${MANIFEST}.orig"
if test ! -f "${ORIG}"; then
  cp "${MANIFEST}" "${ORIG}"
fi

TMP="$(mktemp "${TMPDIR:-/tmp}/manifest.curated.XXXXXX")"
trap 'rm -f "${TMP}"' EXIT INT TERM HUP
: >"${TMP}"

# Extract all distinct families
families="$(awk -F/ '{print $3}' "${ORIG}" | awk -F_ '{print $1}' | sort -u)"

for fam in ${families}; do
  case "${fam}" in
    bash)
      # Preserve latest bash 3.2 for macOS baseline alongside modern releases
      grep "/opt/bash_3.2" "${ORIG}" | sort -V | tail -n 1 >>"${TMP}" || true
      grep "/opt/bash_" "${ORIG}" | grep -v "/opt/bash_3.2" | sort -V | tail -n "$((LIMIT - 1))" >>"${TMP}" || true
      ;;
    dash)
      # Retain modern supported Dash LTS releases
      grep "/opt/dash_0.5.1" "${ORIG}" | sort -V | tail -n "${LIMIT}" >>"${TMP}" || true
      ;;
    ksh)
      # Retain modern ksh93u+m community releases
      grep "/opt/ksh_1\." "${ORIG}" | sort -V | tail -n "${LIMIT}" >>"${TMP}" || true
      ;;
    mksh)
      # Retain modern mksh releases
      grep "/opt/mksh_R5" "${ORIG}" | sort -V | tail -n "${LIMIT}" >>"${TMP}" || true
      ;;
    yash)
      # Retain modern POSIX yash 2.x releases
      grep "/opt/yash_2\." "${ORIG}" | sort -V | tail -n "${LIMIT}" >>"${TMP}" || true
      ;;
    *)
      grep "/opt/${fam}_" "${ORIG}" | sort -V | tail -n "${LIMIT}" >>"${TMP}" || true
      ;;
  esac
done

sort -V "${TMP}" | uniq >"${MANIFEST}"
rm -f "${TMP}"
