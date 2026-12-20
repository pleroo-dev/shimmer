#!/usr/bin/env sh
set -eu

SANDBOX_ROOT="${SHIMMER_SANDBOX_ROOT:-/sandbox}"
SANDBOX_MOUNT="${SHIMMER_SANDBOX_MOUNT:-/scenario}"
SANDBOX_ASSETS="${SHIMMER_SANDBOX_ASSETS:-/opt/shimmer-sandbox}"
SHIMMER_BIN_DIR="${SHIMMER_BIN_DIR:-/opt/shimmer/bin}"
SHELL_MANIFEST="${SHIMMER_SHELL_MANIFEST:-/opt/shvr/manifest.txt}"

SHELL_FAMILY=""
SHELL_VERSION=""
SHELL_EXPLICIT=0
INTERACTIVE=0
VERIFY=0
LIST_MODE=0
SCENARIO_NAME=""

usage() {
  cat <<'EOF'
Usage: entrypoint.sh [OPTIONS] [SCENARIO] [-- COMMAND...]

Options:
  --shell <family>     Override default shell family (e.g., bash, dash, ksh, zsh)
  --version <ver>      Pin shell version prefix or "latest"
  -i, --interactive    Launch interactive shell (or drop into shell after run.sh)
  --verify             Run setup.sh (if present), run.sh (if present), then verify.sh
  --list               List built-in scenarios and available shells
  -h, --help           Show this help and exit

Scenario resolution order:
  1. Positional SCENARIO name under /opt/shimmer-sandbox/scenarios/
  2. Host-mounted /scenario directory (copied read-only into /sandbox)
  3. Blank /sandbox environment with shimmer ready on PATH
EOF
}

list_scenarios() {
  _ls_dir="${SANDBOX_ASSETS}/scenarios"
  if test -d "${_ls_dir}"; then
    for _ls_item in "${_ls_dir}"/*; do
      test -d "${_ls_item}" || continue
      printf '  %s\n' "${_ls_item##*/}"
    done
  fi
}

dir_has_entries() {
  test -d "$1" || return 1
  for _dhe_entry in "$1"/* "$1"/.*; do
    _dhe_base="${_dhe_entry##*/}"
    case "${_dhe_base}" in
      . | ..) continue ;;
    esac
    if test -e "${_dhe_entry}" || test -L "${_dhe_entry}"; then
      return 0
    fi
  done
  return 1
}

copy_tree() {
  _ct_src="$1"
  _ct_dst="$2"
  test -d "${_ct_src}" || return 0
  mkdir -p "${_ct_dst}"
  cp -RP "${_ct_src}/." "${_ct_dst}/"
  # Ensure staged copy is writable even when mounted source is read-only.
  find "${_ct_dst}" ! -type l -exec chmod u+w {} +
}

while test $# -gt 0; do
  case "$1" in
    --shell=*)
      SHELL_FAMILY="${1#*=}"
      SHELL_EXPLICIT=1
      shift
      ;;
    --shell)
      if test $# -lt 2; then
        printf 'Error: --shell requires a family name\n' >&2
        exit 1
      fi
      SHELL_FAMILY="$2"
      SHELL_EXPLICIT=1
      shift 2
      ;;
    --version=*)
      SHELL_VERSION="${1#*=}"
      SHELL_EXPLICIT=1
      shift
      ;;
    --version)
      if test $# -lt 2; then
        printf 'Error: --version requires a version string\n' >&2
        exit 1
      fi
      SHELL_VERSION="$2"
      SHELL_EXPLICIT=1
      shift 2
      ;;
    -i | --interactive)
      INTERACTIVE=1
      shift
      ;;
    --verify)
      VERIFY=1
      shift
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
      if test -z "${SCENARIO_NAME}"; then
        SCENARIO_NAME="$1"
        shift
      else
        printf 'Error: unexpected positional argument: %s\n' "$1" >&2
        usage >&2
        exit 1
      fi
      ;;
  esac
done

if test "${LIST_MODE}" -eq 1; then
  printf 'Built-in scenarios:\n'
  list_scenarios
  printf '\nAvailable shells:\n'
  "${SANDBOX_ASSETS}/resolve-shell.sh" --manifest "${SHELL_MANIFEST}" --list
  exit 0
fi

# Resolve target shell binary
DEFAULT_SHELL="/bin/sh"
if test -f "${SANDBOX_ASSETS}/default-shell"; then
  IFS= read -r DEFAULT_SHELL <"${SANDBOX_ASSETS}/default-shell" || DEFAULT_SHELL="/bin/sh"
fi

if test "${SHELL_EXPLICIT}" -eq 1; then
  if test -z "${SHELL_FAMILY}"; then
    _def_parent="${DEFAULT_SHELL%/*}"
    _def_parent="${_def_parent%/*}"
    _def_entry="${_def_parent##*/}"
    SHELL_FAMILY="${_def_entry%%_*}"
  fi
  RESOLVED_SHELL="$("${SANDBOX_ASSETS}/resolve-shell.sh" \
    --manifest "${SHELL_MANIFEST}" \
    "${SHELL_FAMILY}" "${SHELL_VERSION:-latest}")"
else
  RESOLVED_SHELL="${DEFAULT_SHELL}"
fi

# Resolve scenario directory
SCENARIO_DIR=""
if test -n "${SCENARIO_NAME}"; then
  SCENARIO_DIR="${SANDBOX_ASSETS}/scenarios/${SCENARIO_NAME}"
  if test ! -d "${SCENARIO_DIR}"; then
    printf 'Error: unknown scenario: %s\nAvailable scenarios:\n' "${SCENARIO_NAME}" >&2
    list_scenarios >&2
    exit 1
  fi
elif dir_has_entries "${SANDBOX_MOUNT}"; then
  SCENARIO_DIR="${SANDBOX_MOUNT}"
fi

# Stage ephemeral writable sandbox workspace
mkdir -p \
  "${SANDBOX_ROOT}/.local/bin" \
  "${SANDBOX_ROOT}/.local/profile.d" \
  "${SANDBOX_ROOT}/.config/shimmer" \
  "${SANDBOX_ROOT}/.local/state/shimmer" \
  "${SANDBOX_ROOT}/.local/share"

if test -n "${SCENARIO_DIR}"; then
  copy_tree "${SCENARIO_DIR}/sources" "${SANDBOX_ROOT}/sources"
  copy_tree "${SCENARIO_DIR}/external" "${SANDBOX_ROOT}/external"
  copy_tree "${SCENARIO_DIR}/target" "${SANDBOX_ROOT}/.local"
  copy_tree "${SCENARIO_DIR}/config" "${SANDBOX_ROOT}/.config/shimmer"
  copy_tree "${SCENARIO_DIR}/state" "${SANDBOX_ROOT}/.local/state/shimmer"
fi

HOME="${SANDBOX_ROOT}"
XDG_CONFIG_HOME="${SANDBOX_ROOT}/.config"
XDG_STATE_HOME="${SANDBOX_ROOT}/.local/state"
XDG_DATA_HOME="${SANDBOX_ROOT}/.local/share"
PATH="${SANDBOX_ROOT}/.local/bin:${SHIMMER_BIN_DIR}:${PATH}"
SHELL="${RESOLVED_SHELL}"
SHIMMER_SANDBOX_SCENARIO="${SCENARIO_DIR}"
export HOME XDG_CONFIG_HOME XDG_STATE_HOME XDG_DATA_HOME PATH SHELL SHIMMER_SANDBOX_SCENARIO

cd "${SANDBOX_ROOT}"

if test -n "${SCENARIO_DIR}" && test -f "${SCENARIO_DIR}/env"; then
  set -a
  # shellcheck disable=SC1091 # Scenario env file is resolved dynamically at runtime.
  . "${SCENARIO_DIR}/env"
  set +a
fi

if test -n "${SCENARIO_DIR}" && test -f "${SCENARIO_DIR}/setup.sh"; then
  "${SHELL}" "${SCENARIO_DIR}/setup.sh"
fi

if test $# -gt 0; then
  exec "$@"
fi

if test "${VERIFY}" -eq 1; then
  if test -z "${SCENARIO_DIR}" || test ! -f "${SCENARIO_DIR}/verify.sh"; then
    printf 'Error: --verify requires a scenario with verify.sh\n' >&2
    exit 1
  fi
  if test -f "${SCENARIO_DIR}/run.sh"; then
    "${SHELL}" "${SCENARIO_DIR}/run.sh"
  fi
  "${SHELL}" "${SCENARIO_DIR}/verify.sh"
  exit $?
fi

if test -n "${SCENARIO_DIR}" && test -f "${SCENARIO_DIR}/run.sh"; then
  "${SHELL}" "${SCENARIO_DIR}/run.sh"
  if test "${INTERACTIVE}" -eq 1; then
    printf '\n--- Entering interactive shell (%s) in %s ---\n' "${SHELL}" "${SANDBOX_ROOT}"
    exec "${SHELL}" -i
  fi
  exit 0
fi

if test -n "${SCENARIO_DIR}" && test -f "${SCENARIO_DIR}/README.md"; then
  cat "${SCENARIO_DIR}/README.md"
  printf '\n'
else
  printf 'Shimmer sandbox ready (shell: %s, home: %s)\n' "${SHELL}" "${SANDBOX_ROOT}"
  printf 'Built-in scenarios:\n'
  list_scenarios
  printf '\n'
fi

exec "${SHELL}" -i
