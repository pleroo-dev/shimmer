# shellcheck shell=sh disable=SC2034

# @name log
# @brief Logging and diagnostic output module for shimmer.
# @description Provides strict standard error formatting, ISO-8601 diagnostic
# logs, and user-facing CLI diagnostic helpers.

readonly LOG__LEVEL_DEBUG=0
readonly LOG__LEVEL_INFO=1
readonly LOG__LEVEL_WARN=2
readonly LOG__LEVEL_ERROR=3

LOG__CURRENT_LEVEL="${LOG__CURRENT_LEVEL:=${LOG__LEVEL_INFO}}"

# @description Emits an ISO-8601 formatted diagnostic log message to stderr.
# @arg $1 string Log level name (DEBUG, INFO, WARN, ERROR)
# @arg $2 string Message text
# @arg $3 string Source file name (optional, dynamically resolved if empty)
# @arg $4 string Function name (optional)
# @arg $5 string Line number (optional)
# @return 0 on success
log__msg() {
  _level="${1:-INFO}"
  _msg="${2:-}"
  _file="${3:-}"
  _func="${4:-}"
  _line="${5:-}"

  if test -z "${_file}"; then
    _file="${0##*/}"
  fi

  _ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || date +"%Y-%m-%dT%H:%M:%SZ")"
  _loc="${_file}"
  if test -n "${_func}"; then
    _loc="${_loc}:${_func}"
  fi
  if test -n "${_line}"; then
    _loc="${_loc}:${_line}"
  fi

  printf '[%s] [%s] [%s] %s\n' "${_ts}" "${_level}" "${_loc}" "${_msg}" >&2
  return 0
}

# @description Emits a user-facing plain-text error message to stderr.
# @arg $1 string Error message text
# @return 1
log__err() {
  printf 'shimmer: %s\n' "${1:-}" >&2
  return 1
}

# @description Emits a user-facing plain-text warning message to stderr.
# @arg $1 string Warning message text
# @return 0
log__warn() {
  printf 'shimmer: %s\n' "${1:-}" >&2
  return 0
}
