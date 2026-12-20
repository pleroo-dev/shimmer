#!/usr/bin/env sh
set -eu

# next-version.sh - Compute next Contract+CalVer release version
# Format: v<CONTRACT>.<YYYYMM>.<N> (SemVer 2.0-valid, no leading zeros)

usage() {
  cat <<'EOF'
Usage: scripts/next-version.sh [OPTIONS]

Compute the next Contract+CalVer release version (v<CONTRACT>.<YYYYMM>.<N>).

Options:
  --last-tag <tag>   Override previous release tag (pass "" for no prior tags)
  --date <YYYYMM>    Override current year-month (default: UTC YYYYMM)
  --since-ref <ref>  Override git ref base for breaking-change detection
  --breaking         Force increment of <CONTRACT>
  --bare             Omit leading "v" prefix from output
  --release-info <ref>
                     Require full history at <ref> and print the base and next
                     tags on separate lines (base is "none" if untagged).
                     Cannot be combined with --last-tag, --since-ref, or --bare.
  -h, --help         Display this help message and exit
EOF
}

is_valid_ym() {
  case "$1" in
    [0-9][0-9][0-9][0-9]0[1-9] | [0-9][0-9][0-9][0-9]1[0-2])
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

is_valid_uint() {
  case "$1" in
    "" | *[!0-9]* | 0[0-9]*)
      return 1
      ;;
    *)
      return 0
      ;;
  esac
}

has_breaking_commits() {
  _since="$1"
  test -n "${_since}" || return 1
  command -v git >/dev/null 2>&1 || return 1
  git rev-parse -q --verify "${_since}^{commit}" >/dev/null 2>&1 || return 1

  if ! _subjects="$(git log --format=%s "${_since}..${HISTORY_TIP}" --)"; then
    test "${RELEASE_INFO}" -eq 0 && return 1
    exit 1
  fi
  if printf '%s\n' "${_subjects}" | grep -Eq '^[a-zA-Z0-9_-]+(\([^)]*\))?!:'; then
    return 0
  fi
  if ! _bodies="$(git log --format=%b "${_since}..${HISTORY_TIP}" --)"; then
    test "${RELEASE_INFO}" -eq 0 && return 1
    exit 1
  fi
  printf '%s\n' "${_bodies}" | grep -Eq '^BREAKING[ -]CHANGE:'
}

list_release_tags() {
  git tag --list 'v[0-9]*.[0-9]*.[0-9]*' --sort=-v:refname
}

LAST_TAG=""
LAST_TAG_SET=0
TARGET_YM=""
SINCE_REF=""
SINCE_REF_SET=0
BREAKING=0
BARE=0
RELEASE_INFO=0
HISTORY_TIP=HEAD

while test $# -gt 0; do
  case "$1" in
    --last-tag=*)
      LAST_TAG="${1#--last-tag=}"
      LAST_TAG_SET=1
      ;;
    --last-tag)
      test $# -ge 2 || {
        printf 'Error: --last-tag requires an argument\n' >&2
        exit 2
      }
      shift
      LAST_TAG="$1"
      LAST_TAG_SET=1
      ;;
    --date=*)
      TARGET_YM="${1#--date=}"
      ;;
    --date)
      test $# -ge 2 || {
        printf 'Error: --date requires an argument\n' >&2
        exit 2
      }
      shift
      TARGET_YM="$1"
      ;;
    --since-ref=*)
      SINCE_REF="${1#--since-ref=}"
      SINCE_REF_SET=1
      ;;
    --since-ref)
      test $# -ge 2 || {
        printf 'Error: --since-ref requires an argument\n' >&2
        exit 2
      }
      shift
      SINCE_REF="$1"
      SINCE_REF_SET=1
      ;;
    --breaking)
      BREAKING=1
      ;;
    --bare)
      BARE=1
      ;;
    --release-info)
      test $# -ge 2 && test -n "$2" || {
        printf 'Error: --release-info requires a mainline ref\n' >&2
        exit 2
      }
      shift
      HISTORY_TIP="$1"
      RELEASE_INFO=1
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      printf 'Error: unknown option: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

if test -z "${TARGET_YM}"; then
  TARGET_YM="$(date -u +%Y%m)"
fi

if ! is_valid_ym "${TARGET_YM}"; then
  printf 'Error: invalid --date "%s" (expected YYYYMM with month 01-12)\n' "${TARGET_YM}" >&2
  exit 1
fi

if test "${RELEASE_INFO}" -eq 1; then
  if test "${LAST_TAG_SET}${SINCE_REF_SET}${BARE}" != 000; then
    printf 'Error: --release-info cannot be combined with --last-tag, --since-ref, or --bare\n' >&2
    exit 2
  fi
  if ! HISTORY_TIP="$(git rev-parse --verify --end-of-options "${HISTORY_TIP}^{commit}")"; then
    printf 'Error: mainline ref is unavailable; fetch main and supply a valid ref.\n' >&2
    exit 1
  fi
  if test "$(git rev-parse --is-shallow-repository)" != false; then
    printf 'Error: release history is incomplete; unshallow the checkout and fetch tags.\n' >&2
    exit 1
  fi
  TAGS="$(list_release_tags)"
  LAST_TAG="$(printf '%s\n' "${TAGS}" | head -n 1)"
  if test -n "${LAST_TAG}"; then
    SINCE_REF="refs/tags/${LAST_TAG}"
    if ! git merge-base --is-ancestor "${SINCE_REF}" "${HISTORY_TIP}"; then
      printf 'Error: release tag %s is not in the supplied mainline history; refresh main and tags.\n' "${LAST_TAG}" >&2
      exit 1
    fi
  fi
elif test "${LAST_TAG_SET}" -eq 0 && command -v git >/dev/null 2>&1; then
  LAST_TAG="$(list_release_tags 2>/dev/null | head -n 1 || true)"
fi

if test "${RELEASE_INFO}" -eq 0 && test "${SINCE_REF_SET}" -eq 0 && test -n "${LAST_TAG}"; then
  SINCE_REF="${LAST_TAG}"
fi

if test -z "${LAST_TAG}"; then
  if test "${BREAKING}" -eq 1 || has_breaking_commits "${SINCE_REF}"; then
    NEXT_CONTRACT=2
  else
    NEXT_CONTRACT=1
  fi
  NEXT_YM="${TARGET_YM}"
  NEXT_SEQ=0
else
  case "${LAST_TAG}" in
    v*.*.*)
      _tag_body="${LAST_TAG#v}"
      ;;
    *)
      printf 'Error: invalid --last-tag "%s" (expected v<CONTRACT>.<YYYYMM>.<N>)\n' "${LAST_TAG}" >&2
      exit 1
      ;;
  esac

  PREV_CONTRACT="${_tag_body%%.*}"
  _rest="${_tag_body#*.}"
  PREV_YM="${_rest%%.*}"
  PREV_SEQ="${_rest#*.}"

  case "${PREV_SEQ}" in
    *.*)
      printf 'Error: invalid --last-tag "%s" (expected v<CONTRACT>.<YYYYMM>.<N>)\n' "${LAST_TAG}" >&2
      exit 1
      ;;
  esac

  if ! is_valid_uint "${PREV_CONTRACT}" || ! is_valid_ym "${PREV_YM}" || ! is_valid_uint "${PREV_SEQ}"; then
    printf 'Error: invalid --last-tag "%s" (expected v<CONTRACT>.<YYYYMM>.<N>)\n' "${LAST_TAG}" >&2
    exit 1
  fi

  if test "${TARGET_YM}" -lt "${PREV_YM}"; then
    printf 'Error: calendar regression: target date %s is earlier than previous tag %s (%s)\n' "${TARGET_YM}" "${LAST_TAG}" "${PREV_YM}" >&2
    exit 1
  fi

  if test "${BREAKING}" -eq 0 && has_breaking_commits "${SINCE_REF}"; then
    BREAKING=1
  fi

  if test "${BREAKING}" -eq 1; then
    NEXT_CONTRACT=$((PREV_CONTRACT + 1))
    NEXT_YM="${TARGET_YM}"
    NEXT_SEQ=0
  elif test "${TARGET_YM}" -gt "${PREV_YM}"; then
    NEXT_CONTRACT="${PREV_CONTRACT}"
    NEXT_YM="${TARGET_YM}"
    NEXT_SEQ=0
  else
    NEXT_CONTRACT="${PREV_CONTRACT}"
    NEXT_YM="${PREV_YM}"
    NEXT_SEQ=$((PREV_SEQ + 1))
  fi
fi

if test "${RELEASE_INFO}" -eq 1; then
  printf '%s\n' "${LAST_TAG:-none}"
fi
if test "${BARE}" -eq 1; then
  printf '%s.%s.%s\n' "${NEXT_CONTRACT}" "${NEXT_YM}" "${NEXT_SEQ}"
else
  printf 'v%s.%s.%s\n' "${NEXT_CONTRACT}" "${NEXT_YM}" "${NEXT_SEQ}"
fi
