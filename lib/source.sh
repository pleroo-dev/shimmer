# shellcheck shell=sh disable=SC2034

# @name source
# @brief Persistent source directory management module for shimmer.
# @description Manages configured source roots in sources.list, parsing [sources]
# section, sequence ordering, prefix overrides, tilde expansion,
# and providing directory add, remove, and list functionality.

SOURCE__CONFIG_FILE=""
SOURCE__ACTIVE_SOURCES=""

# @description Computes default <parent>-<source_basename> prefix from a canonical path.
# @arg $1 string Canonical directory path
# @return 0 on success, emits default prefix to stdout
source__default_prefix() {
  _dp_path="${1%/}"
  _dp_base="${_dp_path##*/}"
  _dp_parent="${_dp_path%/*}"
  if test "${_dp_parent}" = "${_dp_path}"; then
    _dp_parent=""
  fi
  _dp_parent_base="${_dp_parent##*/}"
  if test -n "${_dp_parent_base}"; then
    printf '%s-%s\n' "${_dp_parent_base}" "${_dp_base}"
  else
    printf '%s\n' "${_dp_base:--}"
  fi
  return 0
}

# @description Resolves the active sources.list file path.
# @arg $1 string Optional state directory override
# @return 0 on success, emits resolved path to stdout
source__file_path() {
  _state_dir="${1:-${CMD__STATE_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}}}"
  _config_dir="${XDG_CONFIG_HOME:-${HOME}/.config}/shimmer"
  _config_file="${_config_dir}/sources.list"
  _state_file="${_state_dir}/shimmer/sources.list"

  if test -f "${_config_file}"; then
    printf '%s\n' "${_config_file}"
  elif test -f "${_state_file}"; then
    printf '%s\n' "${_state_file}"
  else
    printf '%s\n' "${_config_file}"
  fi
  return 0
}

# @description Reads and parses the active sources.list configuration.
# @arg $1 string Optional custom sources file path
# @return 0 on success
source__read() {
  _file="${1:-}"
  if test -z "${_file}"; then
    _file="$(source__file_path)"
  fi
  SOURCE__CONFIG_FILE="${_file}"
  SOURCE__ACTIVE_SOURCES=""

  test -f "${_file}" || return 0

  # Check if legacy non-section format or declarative [sources] format
  if ! grep -Eq '^[[:space:]]*\[' "${_file}" 2>/dev/null; then
    # Legacy flat file
    while IFS= read -r _line || test -n "${_line}"; do
      _line="${_line%"${_line##*[![:space:]]}"}"
      _line="${_line#"${_line%%[![:space:]]*}"}"
      case "${_line}" in
        "" | "#"*) continue ;;
      esac
      _p="${_line}"
      case "${_p}" in
        "~") _p="${HOME}" ;;
        '~'/*) _p="${HOME}/${_p#'~'/}" ;;
      esac
      if test -d "${_p}"; then
        _canon="$(realpath "${_p}" 2>/dev/null || printf '%s' "${_p}")"
        _pfx="$(source__default_prefix "${_canon}")"
        SOURCE__ACTIVE_SOURCES="${SOURCE__ACTIVE_SOURCES}${_canon}	50	${_pfx}	0
"
      else
        printf 'Warning: Configured source directory does not exist: %s\n' "${_p}" >&2
      fi
    done <"${_file}"
    return 0
  fi

  _parsed="$(HOME="${HOME}" awk '
    BEGIN {
      section = "sources"
      home = ENVIRON["HOME"]
    }
    {
      sub(/#.*/, "")
      sub(/^[ \t\r\n]+/, "")
      sub(/[ \t\r\n]+$/, "")
      if (length($0) == 0) next

      if ($0 ~ /^\[[a-zA-Z0-9_-]+\]$/) {
        sec = tolower($0)
        gsub(/(\[|\])/, "", sec)
        section = sec
        next
      }

      if (section == "sources") {
        line = $0
        gsub(/,/, " ", line)
        p = ""
        s = "50"
        pfx = ""
        has_custom_pfx = 0

        # Tokenize preserving double-quoted strings
        n = 0
        len = length(line)
        in_q = 0
        cur_tok = ""
        for (idx = 1; idx <= len; idx++) {
          c = substr(line, idx, 1)
          if (c == "\"") {
            in_q = !in_q
          } else if ((c == " " || c == "\t") && !in_q) {
            if (cur_tok != "") {
              tokens[++n] = cur_tok
              cur_tok = ""
            }
          } else {
            cur_tok = cur_tok c
          }
        }
        if (cur_tok != "") {
          tokens[++n] = cur_tok
        }

        for (i = 1; i <= n; i++) {
          tok = tokens[i]
          if (tok == "") continue
          eq = index(tok, "=")
          if (eq > 0) {
            orig_k = tolower(substr(tok, 1, eq - 1))
            v = substr(tok, eq + 1)
          } else {
            orig_k = ""
            v = tok
          }
          if (orig_k == "path" || orig_k == "p" || (orig_k == "" && p == "")) {
            p = v
          } else if (orig_k == "sequence" || orig_k == "s" || orig_k == "priority") {
            s = v
          } else if (orig_k == "prefix" || orig_k == "pfx" || orig_k == "as" || orig_k == "a") {
            pfx = v
            has_custom_pfx = 1
          }
        }
        if (p == "~") {
          p = home
        } else if (substr(p, 1, 2) == "~/") {
          p = home substr(p, 2)
        }
        if (p != "") {
          print "SRC\t" p "\t" s "\t" (pfx == "" ? "-" : pfx) "\t" has_custom_pfx
        }
      }
    }
  ' "${_file}")"

  while IFS='	' read -r _type _col1 _col2 _col3 _col4; do
    case "${_type}" in
      SRC)
        _s_path="${_col1}"
        _s_seq="${_col2}"
        _s_pfx="${_col3}"
        test "${_s_pfx}" = "-" && _s_pfx=""
        _s_custom="${_col4}"
        case "${_s_seq}" in
          "" | *[!0-9]*) _s_seq=50 ;;
        esac
        if test -d "${_s_path}"; then
          _s_canon="$(realpath "${_s_path}" 2>/dev/null || printf '%s' "${_s_path}")"
          if test "${_s_custom}" = "1" && test -n "${_s_pfx}"; then
            _pfx_token="${_s_pfx}"
          else
            _pfx_token="$(source__default_prefix "${_s_canon}")"
            _s_custom=0
          fi
          SOURCE__ACTIVE_SOURCES="${SOURCE__ACTIVE_SOURCES}${_s_canon}	${_s_seq}	${_pfx_token}	${_s_custom}
"
        else
          printf 'Warning: Configured source directory does not exist: %s\n' "${_s_path}" >&2
        fi
        ;;
    esac
  done <<EOF
${_parsed}
EOF
  return 0
}

# @description Adds one or more source directory entries to sources.list.
# @arg $1 string Target sources file path (or empty for default)
# @arg $@ Operands (paths, sequence=..., prefix=...)
# @return 0 on success, 1 on invalid path
source__add() {
  _file="${1:-}"
  if test -z "${_file}"; then
    _file="$(source__file_path)"
  fi
  shift || true

  if test $# -eq 0; then
    log__err "shimmer dir add requires at least one directory argument"
    return 1
  fi

  _parent_dir="${_file%/*}"
  test -d "${_parent_dir}" || mkdir -p "${_parent_dir}"
  test -f "${_file}" || touch "${_file}"

  _curr_path=""
  _curr_seq=""
  _curr_pfx=""
  _curr_pfx_key="prefix"

  _commit_entry() {
    test -n "${_curr_path}" || return 0
    _e_path="${_curr_path}"
    case "${_e_path}" in
      "~") _e_path="${HOME}" ;;
      '~'/*) _e_path="${HOME}/${_e_path#'~'/}" ;;
    esac

    _canon="$(realpath "${_e_path}" 2>/dev/null || true)"
    if test -z "${_canon}" || test ! -d "${_canon}"; then
      log__err "Source directory does not exist: ${_curr_path}"
      return 1
    fi

    _formatted="path=${_canon}"
    case "${_canon}" in
      *[[:space:]]*) _formatted="path=\"${_canon}\"" ;;
    esac
    if test -n "${_curr_seq}"; then
      _formatted="${_formatted} sequence=${_curr_seq}"
    fi
    if test -n "${_curr_pfx}"; then
      _pfx_key="prefix"
      test "${_curr_pfx_key}" = "as" && _pfx_key="as"
      case "${_curr_pfx}" in
        *[[:space:]]*) _formatted="${_formatted} ${_pfx_key}=\"${_curr_pfx}\"" ;;
        *) _formatted="${_formatted} ${_pfx_key}=${_curr_pfx}" ;;
      esac
    fi

    # Deduplicate: check if path is already configured in file
    if grep -Fq "${_canon}" "${_file}" 2>/dev/null; then
      return 0
    fi

    if grep -Eq '^[[:space:]]*\[sources\]' "${_file}" 2>/dev/null; then
      _tmp="${_file}.tmp.$$"
      awk -v entry="${_formatted}" '
        BEGIN { inserted = 0 }
        /^[ \t]*\[sources\]/ {
          print $0
          print entry
          inserted = 1
          next
        }
        { print }
        END {
          if (inserted == 0) {
            print "[sources]"
            print entry
          }
        }
      ' "${_file}" >"${_tmp}"
      mv -f "${_tmp}" "${_file}"
    elif grep -Eq '^[[:space:]]*\[' "${_file}" 2>/dev/null; then
      _tmp="${_file}.tmp.$$"
      printf '[sources]\n%s\n' "${_formatted}" | cat - "${_file}" >"${_tmp}"
      mv -f "${_tmp}" "${_file}"
    else
      if test -s "${_file}"; then
        _tmp="${_file}.tmp.$$"
        {
          printf '[sources]\n'
          while IFS= read -r _old_line || test -n "${_old_line}"; do
            _trimmed="${_old_line#"${_old_line%%[![:space:]]*}"}"
            _trimmed="${_trimmed%"${_trimmed##*[![:space:]]}"}"
            case "${_trimmed}" in
              "" | "#"*)
                printf '%s\n' "${_old_line}"
                ;;
              path=* | p=*)
                printf '%s\n' "${_old_line}"
                ;;
              *)
                case "${_trimmed}" in
                  *[[:space:]]*) printf 'path="%s"\n' "${_trimmed}" ;;
                  *) printf 'path=%s\n' "${_trimmed}" ;;
                esac
                ;;
            esac
          done <"${_file}"
          printf '%s\n' "${_formatted}"
        } >"${_tmp}"
        mv -f "${_tmp}" "${_file}"
      else
        printf '[sources]\n%s\n' "${_formatted}" >>"${_file}"
      fi
    fi
    return 0
  }

  while test $# -gt 0; do
    _op="$1"
    shift
    _k=""
    _v=""
    case "${_op}" in
      *=*)
        _k="${_op%%=*}"
        _v="${_op#*=}"
        ;;
      *)
        _v="${_op}"
        ;;
    esac

    case "${_k}" in
      path | p)
        if test -n "${_curr_path}"; then
          _commit_entry || return 1
          _curr_path=""
          _curr_seq=""
          _curr_pfx=""
        fi
        _curr_path="${_v}"
        ;;
      sequence | s | priority)
        _curr_seq="${_v}"
        ;;
      prefix | P)
        _curr_pfx="${_v}"
        _curr_pfx_key="prefix"
        ;;
      as | a)
        _curr_pfx="${_v}"
        _curr_pfx_key="as"
        ;;
      "")
        if test -n "${_curr_path}"; then
          _commit_entry || return 1
          _curr_path=""
          _curr_seq=""
          _curr_pfx=""
        fi
        _curr_path="${_v}"
        ;;
      *)
        log__err "Unknown attribute: ${_op}"
        return 1
        ;;
    esac
  done

  _commit_entry || return 1
  return 0
}

# @description Removes source directory entries from sources.list.
# @arg $1 string Target sources file path (or empty for default)
# @arg $@ Directories to remove
# @return 0 on success
source__remove() {
  _file="${1:-}"
  if test -z "${_file}"; then
    _file="$(source__file_path)"
  fi
  shift || true

  test -f "${_file}" || return 0

  while test $# -gt 0; do
    _operand="$1"
    shift
    case "${_operand}" in
      "~") _operand="${HOME}" ;;
      '~'/*) _operand="${HOME}/${_operand#'~'/}" ;;
    esac
    _canon="$(realpath "${_operand}" 2>/dev/null || printf '%s' "${_operand}")"

    _tmp="${_file}.tmp.$$"
    awk -v target="${_canon}" -v home="${HOME}" '
      {
        line = $0
        sub(/#.*/, "", line)
        sub(/^[ \t]+/, "", line)
        sub(/[ \t]+$/, "", line)
        if (line ~ /^\[.*\]$/) {
          print $0
          next
        }
        p = ""
        n = 0
        len = length(line)
        in_q = 0
        cur_tok = ""
        for (idx = 1; idx <= len; idx++) {
          c = substr(line, idx, 1)
          if (c == "\"") {
            in_q = !in_q
          } else if ((c == " " || c == "\t") && !in_q) {
            if (cur_tok != "") {
              tokens[++n] = cur_tok
              cur_tok = ""
            }
          } else {
            cur_tok = cur_tok c
          }
        }
        if (cur_tok != "") {
          tokens[++n] = cur_tok
        }

        for (i = 1; i <= n; i++) {
          tok = tokens[i]
          tok_lower = tolower(tok)
          if (tok_lower ~ /^(path|p)=/) {
            sub(/^[a-zA-Z]+=[ \t]*/, "", tok)
            p = tok
            break
          } else if (tok !~ /=/ && p == "") {
            p = tok
            break
          }
        }
        if (p == "~") {
          p = home
        } else if (substr(p, 1, 2) == "~/") {
          p = home substr(p, 2)
        }
        if (p == target) next
        print $0
      }
    ' "${_file}" >"${_tmp}"
    mv -f "${_tmp}" "${_file}"
  done
  return 0
}

# @description Prints configured sources line by line.
# @arg $1 string Optional sources file path
# @return 0
source__list() {
  _file="${1:-}"
  source__read "${_file}"

  if test -z "${SOURCE__ACTIVE_SOURCES}"; then
    printf 'No sources configured.\n'
    return 0
  fi

  while IFS='	' read -r _src _seq _pfx _custom; do
    test -n "${_src}" || continue
    printf '%s (sequence=%s, prefix=%s)\n' "${_src}" "${_seq}" "${_pfx}"
  done <<EOF
${SOURCE__ACTIVE_SOURCES}
EOF
  return 0
}
