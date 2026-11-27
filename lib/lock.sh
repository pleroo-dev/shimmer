# shellcheck shell=sh

# @name lock
# @brief Atomic process locking module for shimmer.
# @description Provides target-directory-based atomic process locking to prevent
# concurrent link modifications.

LOCK__FILE=""

# @description Computes lock directory path based on state directory and target path.
# @arg $1 string State directory
# @arg $2 string Target directory
# @return 0 on success, emits lock path to stdout
lock__path() {
  _state_dir="${1:-}"
  _target_dir="${2:-}"

  _cksum="$(printf '%s' "${_target_dir}" | cksum 2>/dev/null)"
  _cksum="${_cksum%% *}"

  printf '%s/shimmer-%s.lock.d\n' "${_state_dir}" "${_cksum}"
  return 0
}

# @description Acquires atomic process lock for the specified target using mkdir.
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
  _lock_dir="$(lock__path "${_state_dir}" "${_target_dir}")"
  LOCK__FILE="${_lock_dir}"

  # Attempt atomic directory creation
  if mkdir "${_lock_dir}" 2>/dev/null; then
    printf '%s\n' "$$" >"${_lock_dir}/pid" 2>/dev/null || true
    return 0
  fi

  # Lock directory or legacy lock file exists; inspect PID
  _pid_file="${_lock_dir}/pid"
  _existing_pid=""
  if test -f "${_pid_file}"; then
    _existing_pid="$(head -n 1 "${_pid_file}" 2>/dev/null || true)"
  elif test -f "${_lock_dir}"; then
    _existing_pid="$(head -n 1 "${_lock_dir}" 2>/dev/null || true)"
  fi

  if test -n "${_existing_pid}" && kill -0 "${_existing_pid}" 2>/dev/null; then
    log__err "Active process (${_existing_pid}) holds lock for ${_target_dir}."
    return 1
  fi

  log__warn "Reclaiming stale lock for ${_target_dir} (PID ${_existing_pid:-unknown})."
  rm -rf "${_lock_dir}" 2>/dev/null || true

  if mkdir "${_lock_dir}" 2>/dev/null; then
    printf '%s\n' "$$" >"${_lock_dir}/pid" 2>/dev/null || true
    return 0
  fi

  log__err "Conflict acquiring lock for ${_target_dir}."
  return 1
}

# @description Releases the acquired process lock if held by current process.
# @return 0 on success
lock__release() {
  if test -n "${LOCK__FILE}"; then
    _pid_file="${LOCK__FILE}/pid"
    _pid=""
    if test -f "${_pid_file}"; then
      _pid="$(head -n 1 "${_pid_file}" 2>/dev/null || true)"
    elif test -f "${LOCK__FILE}"; then
      _pid="$(head -n 1 "${LOCK__FILE}" 2>/dev/null || true)"
    fi
    if test "${_pid}" = "$$"; then
      rm -rf "${LOCK__FILE}" 2>/dev/null || true
    fi
  fi
  LOCK__FILE=""
  return 0
}
