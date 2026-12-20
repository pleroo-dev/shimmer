#!/usr/bin/env sh
set -eu

usage() {
  printf '%s\n' 'Usage: release-check.sh --mainline <ref> --title <PR title> [--breaking] [--baseline] [--date YYYYMM]'
}

fail() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

mainline=
title=
release_date=
breaking=false
baseline=false
while test "$#" -gt 0; do
  case "$1" in
    --mainline | --title | --date)
      test "$#" -ge 2 && test -n "$2" || fail "$1 requires a value"
      case "$1" in
        --mainline) mainline="$2" ;;
        --title) title="$2" ;;
        --date) release_date="$2" ;;
      esac
      shift
      ;;
    --breaking) breaking=true ;;
    --baseline) baseline=true ;;
    -h | --help)
      usage
      exit 0
      ;;
    *) fail "unknown option: $1" ;;
  esac
  shift
done
if test -z "${mainline}" || test -z "${title}"; then
  usage >&2
  fail 'supply the mainline ref and intended Release PR title'
fi

cd "$(dirname "$0")/.."
set -- --release-info "${mainline}"
if test "${breaking}" = true; then set -- "$@" --breaking; fi
if test -n "${release_date}"; then set -- "$@" --date "${release_date}"; fi
version_info="$(scripts/next-version.sh "$@")"
base_tag="$(printf '%s\n' "${version_info}" | head -n 1)"
expected_tag="$(printf '%s\n' "${version_info}" | tail -n 1)"
if test "${base_tag}" = none && test "${baseline}" = false; then
  fail 'no release tag found; fetch tags, or pass --baseline for an intentionally untagged release'
fi
if test "${base_tag}" != none && test "${baseline}" = true; then
  fail "--baseline requires an untagged repository; found ${base_tag}"
fi
printf 'Mainline: %s\nBase tag: %s\nExpected tag: %s\n' "${mainline}" "${base_tag}" "${expected_tag}"

status=0
expected_title="chore(release): ${expected_tag}"
if test "${title}" != "${expected_title}"; then
  printf 'Error: Release PR title must be "%s".\n' "${expected_title}" >&2
  status=1
fi
expected_version="${expected_tag#v}"
if ! test -r VERSION || ! awk -v expected="${expected_version}" '
  END { exit !(NR == 1 && $0 == expected) }
' VERSION; then
  printf 'Error: VERSION must contain only "%s".\n' "${expected_version}" >&2
  status=1
fi
if ! test -r CHANGELOG.md || ! awk -v expected="[${expected_tag}]" '
  /^## \[/ { matches = ($2 == expected); exit }
  END { exit !matches }
' CHANGELOG.md; then
  printf 'Error: the newest CHANGELOG.md release entry must be [%s].\n' "${expected_tag}" >&2
  status=1
fi
if ! scripts/build.sh --check; then
  status=1
fi
exit "${status}"
