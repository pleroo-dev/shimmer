# shellcheck shell=sh disable=SC2034

# @name log
# @brief Logging and diagnostic output module for shimmer.
# @description Provides user-facing CLI diagnostic helpers.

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
