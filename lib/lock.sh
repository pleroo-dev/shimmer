# shellcheck shell=sh

# @name lock
# @brief Atomic process locking module for shimmer.
# @description Provides target-directory-based process locking to prevent
# concurrent link modifications.

LOCK__FILE=""

# @description Computes lock file path based on state directory and target path.
# @arg $1 string State directory
# @arg $2 string Target directory
# @return 0 on success, emits lock path to stdout
lock__path() {
  _state_dir="${1:-}"
  _target_dir="${2:-}"

  _cksum="$(printf '%s' "${_target_dir}" | cksum 2>/dev/null)"
  _cksum="${_cksum%% *}"

  printf '%s/shimmer-%s.lock\n' "${_state_dir}" "${_cksum}"
  return 0
}

# @description Acquires atomic process lock for the specified target.
# @arg $1 string State directory
# @arg $2 string Target directory
# @return 0 on success, 1 on active lock conflict
lock__acquire() {
  _state_dir="${1:-}"
  _target_dir="${2:-}"

  if test -z "${_state_dir}" || test -z "${_target_dir}"; then
    log__err "lock__acquire: state_dir and target_dir are required"
    return 1
  fi

  mkdir -p "${_state_dir}" 2>/dev/null || true
  _lock_file="$(lock__path "${_state_dir}" "${_target_dir}")"
  LOCK__FILE="${_lock_file}"

  # Check if lock exists
  if test -f "${_lock_file}"; then
    _existing_pid="$(head -n 1 "${_lock_file}" 2>/dev/null || true)"
    if test -n "${_existing_pid}" && kill -0 "${_existing_pid}" 2>/dev/null; then
      log__err "Active process (${_existing_pid}) holds lock for ${_target_dir}."
      return 1
    fi
    log__warn "Reclaiming stale lock for ${_target_dir} (PID ${_existing_pid:-unknown})."
    rm -f "${_lock_file}" 2>/dev/null || true
  fi

  # Atomically write lock using temporary file
  _tmp_lock="${_lock_file}.$$.tmp"
  printf '%s\n' "$$" >"${_tmp_lock}"
  if ln "${_tmp_lock}" "${_lock_file}" 2>/dev/null; then
    rm -f "${_tmp_lock}" 2>/dev/null || true
    return 0
  else
    if (
      set -C
      printf '%s\n' "$$" >"${_lock_file}"
    ) 2>/dev/null; then
      rm -f "${_tmp_lock}" 2>/dev/null || true
      return 0
    fi
    rm -f "${_tmp_lock}" 2>/dev/null || true
    log__err "Conflict acquiring lock for ${_target_dir}."
    return 1
  fi
}

# @description Releases the acquired process lock if held by current process.
# @return 0 on success
lock__release() {
  if test -n "${LOCK__FILE}" && test -f "${LOCK__FILE}"; then
    _pid="$(head -n 1 "${LOCK__FILE}" 2>/dev/null || true)"
    if test "${_pid}" = "$$"; then
      rm -f "${LOCK__FILE}" 2>/dev/null || true
    fi
  fi
  LOCK__FILE=""
  return 0
}
