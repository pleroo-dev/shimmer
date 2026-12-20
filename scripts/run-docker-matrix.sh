#!/bin/sh
set -eu

FAMILY=""
COMPARE_SHELL="${SHIMMER_SHELL_COMPARE:-/opt/dash_0.5.12/bin/dash}"
MATCH_PATTERN="${SHIMMER_SHELL_MATCH:-bash_3.2*|bash_5*|busybox*|dash_0.5.1*|ksh*|mksh*|yash*}"
IMAGE_TAG="${SHIMMER_DOCKER_IMAGE:-shimmer-test}"

while test $# -gt 0; do
  case "$1" in
    bash | dash | ksh | yash)
      FAMILY="$1"
      shift
      ;;
    --compare=*)
      COMPARE_SHELL="${1#*=}"
      shift
      ;;
    --compare)
      COMPARE_SHELL="$2"
      shift 2
      ;;
    --match=*)
      MATCH_PATTERN="${1#*=}"
      shift
      ;;
    --match)
      MATCH_PATTERN="$2"
      shift 2
      ;;
    --image=*)
      IMAGE_TAG="${1#*=}"
      shift
      ;;
    --image)
      IMAGE_TAG="$2"
      shift 2
      ;;
    --)
      shift
      break
      ;;
    *) shift ;;
  esac
done

if ! command -v docker >/dev/null 2>&1; then
  printf 'Error: docker is required for container matrix verification\n' >&2
  exit 1
fi

if test -n "${FAMILY}"; then
  docker run --rm \
    --env SHIMMER_HOST_ARCH="$(uname -m)" \
    --env GITHUB_ACTIONS="${GITHUB_ACTIONS:-}" \
    --env RUNNER_NAME="${RUNNER_NAME:-}" \
    --env SHIMMER_SHELL_COMPARE="${COMPARE_SHELL}" \
    --env MISE_YES=1 \
    --env MISE_AUTO_INSTALL=0 \
    --volume "${PWD}:/workspace" -w /workspace "${IMAGE_TAG}" \
    /usr/local/bin/mise run --skip-deps test "${FAMILY}"
else
  docker run --rm \
    --env SHIMMER_HOST_ARCH="$(uname -m)" \
    --env GITHUB_ACTIONS="${GITHUB_ACTIONS:-}" \
    --env RUNNER_NAME="${RUNNER_NAME:-}" \
    --env MISE_YES=1 \
    --env MISE_AUTO_INSTALL=0 \
    --volume "${PWD}:/workspace" -w /workspace "${IMAGE_TAG}" \
    --compare "${COMPARE_SHELL}" \
    --match "${MATCH_PATTERN}" \
    -- \
    -c 'export SHIMMER_TEST_SHELL="$0" && mise run --skip-deps test'
fi
