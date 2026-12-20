# shellcheck shell=sh

# @name lock
# @brief Cooperative writer locks keyed by canonical resource paths.

LOCK__HELD=""

# SYNC CONTRACT: Keep lock path and .guard creation protocol in sync with _shimmer_publish in profile.d/load-manifest.sh.
_lock__guard() (
  if test -e "$1" || test -L "$1"; then return 1; fi
  umask 077
  set -C
  printf '%s\n' "$$" >"$1"
) 2>/dev/null

# @description Returns the lock directory for an absolute canonical resource.
# @arg $1 string Resource path
lock__path() {
  printf '%s/.%s.shimmer-lock.d\n' "${1%/*}" "${1##*/}"
}

# @description Serializes creation and reclamation of one resource lock.
_lock__take() {
  if test -e "$1" || test -L "$1"; then
    _lock_pid=""
    if test ! -L "$1" && test -f "$1/pid" && test ! -L "$1/pid"; then
      IFS= read -r _lock_pid <"$1/pid" || _lock_pid=""
    fi
    case "${_lock_pid}" in
      "" | 0* | *[!0-9]*)
        log__err "Unknown lock owner at $1. Stop all writers before removing it."
        return 1
        ;;
    esac
    # A failed kill -0 alone cannot distinguish a dead owner from permission denial.
    if kill -0 "${_lock_pid}" 2>/dev/null; then
      log__err "Active process (${_lock_pid}) holds lock at $1."
      return 1
    fi
    if ! _lock_processes="$(ps -A -o pid=)" ||
      printf '%s\n' "${_lock_processes}" | grep -Eq "^[[:space:]]*${_lock_pid}[[:space:]]*$"; then
      log__err "Cannot verify that lock owner ${_lock_pid} is dead at $1."
      return 1
    fi
    log__warn "Reclaiming stale lock at $1 (PID ${_lock_pid})."
    rm -f "$1/pid" && rmdir "$1" || return 1
  fi

  mkdir "$1" && printf '%s\n' "$$" >"$1/pid" || return 1
  LOCK__HELD="$1
${LOCK__HELD}"
}

# @description Acquires a canonical resource lock without blocking on another writer.
# @arg $1 string Canonical resource path
lock__acquire() {
  case "$1" in
    *'
'*)
      log__err "Resource paths must not contain newlines: $1"
      return 1
      ;;
  esac
  _lock_dir="$(lock__path "$1")"
  case "
${LOCK__HELD}" in
    *"
${_lock_dir}
"*) return 0 ;;
  esac
  mkdir -p "${_lock_dir%/*}" || return 1
  _lock_status=0
  # The guard is acquired here so we never remove one created by a contender.
  if ! _lock__guard "${_lock_dir}.guard"; then
    log__err "Lock transition in progress: ${_lock_dir}.guard. If abandoned, stop all writers before removing it."
    return 1
  fi
  _lock__take "${_lock_dir}" || _lock_status=1
  rm -f "${_lock_dir}.guard" || return 1
  return "${_lock_status}"
}

# @description Releases acquired locks in reverse order.
lock__release() {
  while IFS= read -r _lock_dir; do
    test -n "${_lock_dir}" || continue
    _lock_attempt=0
    until _lock__guard "${_lock_dir}.guard"; do
      _lock_attempt=$((_lock_attempt + 1))
      if test "${_lock_attempt}" -ge 3; then
        log__warn "Could not release ${_lock_dir}: transition guard still exists."
        break
      fi
      sleep 1
    done
    test "${_lock_attempt}" -lt 3 || continue
    if IFS= read -r _lock_pid <"${_lock_dir}/pid" && test "${_lock_pid}" = "$$"; then
      if ! { rm -f "${_lock_dir}/pid" && rmdir "${_lock_dir}"; }; then
        log__warn "Could not release ${_lock_dir}."
      fi
    fi
    rm -f "${_lock_dir}.guard" || log__warn "Could not remove ${_lock_dir}.guard."
  done <<EOF
${LOCK__HELD}
EOF
  LOCK__HELD=""
}
