# shellcheck shell=sh disable=SC2034 # SOURCE__* globals are consumed by other bundled modules and tests.

# @name source
# @brief Reads and atomically updates the package source registry.

SOURCE__CONFIG_FILE=""
SOURCE__ACTIVE_SOURCES=""

# @description Computes default <parent>-<source_basename> prefix.
# @arg $1 string Canonical directory path
source__default_prefix() {
  _dp_path="${1%/}"
  _dp_base="${_dp_path##*/}"
  _dp_parent="${_dp_path%/*}"
  _dp_parent_base="${_dp_parent##*/}"
  if test "${_dp_parent}" != "${_dp_path}" && test -n "${_dp_parent_base}"; then
    printf '%s-%s\n' "${_dp_parent_base}" "${_dp_base}"
  else
    printf '%s\n' "${_dp_base:--}"
  fi
}

# @description Resolves the active registry, preferring XDG config over legacy state.
source__file_path() {
  _sf_state="${1:-${CMD__STATE_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}}}"
  _sf_config="${XDG_CONFIG_HOME:-${HOME}/.config}/shimmer/sources.list"
  _sf_legacy="${_sf_state}/shimmer/sources.list"
  if test ! -f "${_sf_config}" && test -f "${_sf_legacy}"; then
    _sf_config="${_sf_legacy}"
  fi
  if test -L "${_sf_config}"; then
    realpath "${_sf_config}"
  else
    printf '%s\n' "${_sf_config}"
  fi
}

_source__is_declarative() {
  grep -Eq '^[[:space:]]*\[' "$1"
}

# Emits physical line number, path, sequence, and prefix. Keeping line numbers
# lets mutations preserve unmodified line content and sections.
_source__records() {
  test -f "$1" || return 0
  _sr_flat=1
  if _source__is_declarative "$1"; then _sr_flat=0; fi
  awk -v flat="${_sr_flat}" '
    function trim(s) {
      sub(/^[ \t\r]+/, "", s)
      sub(/[ \t\r]+$/, "", s)
      return s
    }
    function attribute(word,    key, v, eq) {
      eq = index(word, "=")
      if (eq == 0) {
        if (path == "") path = word
        return
      }
      key = tolower(substr(word, 1, eq-1))
      v = substr(word, eq+1)
      if (key == "path" || key == "p") path = v
      if (key == "sequence" || key == "s" || key == "priority") seq = v
      if (key == "prefix" || key == "pfx" || key == "as" || key == "a") prefix = v
    }
    BEGIN { section = "sources"; home = ENVIRON["HOME"] }
    {
      line = trim($0)
      if (line == "" || line ~ /^#/) next
      if (!flat && line ~ /^\[[a-zA-Z0-9_-]+\]([ \t]*#.*)?$/) {
        section = tolower(substr(line, 2, index(line, "]") - 2))
        next
      }
      if (section != "sources") next
      path = ""; seq = "50"; prefix = "-"
      if (flat) {
        path = line
      } else {
        token = ""; quoted = 0
        for (i = 1; i <= length(line); i++) {
          c = substr(line, i, 1)
          if (c == "\"") quoted = !quoted
          else if (!quoted && c == "#") break
          else if (!quoted && c ~ /[ \t,]/) {
            if (token != "") attribute(token)
            token = ""
          } else token = token c
        }
        if (quoted) exit 2
        if (token != "") attribute(token)
      }
      if (path == "") next
      if (path ~ /[\t\r]/ || prefix ~ /[\t\r]/) exit 2
      if (path == "~") path = home
      else if (substr(path, 1, 2) == "~/") path = home substr(path, 2)
      if (seq !~ /^[0-9]+$/) seq = "50"
      if (prefix == "") prefix = "-"
      printf "%d\t%s\t%s\t%s\n", NR, path, seq, prefix
    }
  ' "$1" || {
    log__err "Invalid source registry entry in $1"
    return 1
  }
}

# @description Loads existing configured roots and their attributes.
# @arg $1 string Optional registry override
source__read() {
  SOURCE__CONFIG_FILE="${1:-${SOURCE__READ_OVERRIDE:-}}"
  if test -z "${SOURCE__CONFIG_FILE}"; then
    SOURCE__CONFIG_FILE="$(source__file_path)" || return 1
  fi
  SOURCE__ACTIVE_SOURCES=""
  _sr_entries="$(_source__records "${SOURCE__CONFIG_FILE}")" || return 1
  while IFS='	' read -r _sr_line _sr_path _sr_seq _sr_prefix; do
    test -n "${_sr_line}" || continue
    if test "${_sr_path}" = "${LINK__OVERLAY_DIR:-}" && test -d "${LINK__OVERLAY_STAGE:-}"; then
      _sr_canon="${_sr_path}"
    elif test -d "${_sr_path}"; then
      _sr_canon="$(realpath "${_sr_path}")" || return 1
    else
      log__warn "Warning: Configured source directory does not exist: ${_sr_path}"
      continue
    fi
    _sr_custom=1
    if test "${_sr_prefix}" = "-"; then
      _sr_prefix="$(source__default_prefix "${_sr_canon}")" || return 1
      _sr_custom=0
    fi
    SOURCE__ACTIVE_SOURCES="${SOURCE__ACTIVE_SOURCES}${_sr_canon}	${_sr_seq}	${_sr_prefix}	${_sr_custom}
"
  done <<EOF
${_sr_entries}
EOF
}

_source__format_value() {
  case "$1" in
    *'"'* | *"$(printf '\r')"* | *'	'* | *'
'*)
      log__err "Registry values cannot contain double quotes, tabs, or newlines: $1"
      return 1
      ;;
    *[[:space:],#]*) printf '"%s"' "$1" ;;
    *) printf '%s' "$1" ;;
  esac
}

_source__canonical() {
  case "$1" in
    "~") set -- "${HOME}" ;;
    '~'/*) set -- "${HOME}/${1#'~'/}" ;;
  esac
  if test -d "$1"; then
    realpath "$1"
  elif command -v link__canonical_dir >/dev/null 2>&1; then
    link__canonical_dir "$1"
  else
    printf '%s\n' "$1"
  fi
}

# Runs in the batch writer; the caller publishes only after all entries pass.
_source__queue_entry() {
  _sa_path="$(_source__canonical "${_sa_path}")" || return 1
  if ! { test -d "${_sa_path}" ||
    { test "${_sa_path}" = "${LINK__OVERLAY_DIR:-}" && test -d "${LINK__OVERLAY_STAGE:-}"; }; }; then
    log__err "Source directory does not exist: ${_sa_path}"
    return 1
  fi
  if test -n "${_sa_seq}"; then
    case "${_sa_seq}" in
      *[!0-9]*)
        log__err "Invalid source sequence: ${_sa_seq}"
        return 1
        ;;
    esac
  fi
  _sa_value="$(_source__format_value "${_sa_path}")" || return 1
  _sa_entry="path=${_sa_value}${_sa_seq:+ sequence=${_sa_seq}}"
  if test -n "${_sa_prefix}"; then
    _sa_value="$(_source__format_value "${_sa_prefix}")" || return 1
    _sa_entry="${_sa_entry} ${_sa_prefix_key}=${_sa_value}"
  fi
  case "${_sa_known}" in
    *"
${_sa_path}
"*) return 0 ;;
  esac
  _sa_known="${_sa_known}${_sa_path}
"
  _sa_additions="${_sa_additions}${_sa_entry}
"
}

# @description Validates and adds a batch in one registry replacement.
# @arg $1 string Registry path or empty for default
# @arg $@ string Directory paths and attributes
source__add() (
  _sa_file="${1:-}"
  shift
  if test -z "${_sa_file}"; then _sa_file="$(source__file_path)" || return 1; fi
  if test "$#" -eq 0; then
    log__err "shimmer dir add requires at least one directory argument"
    return 1
  fi
  _sa_known='
'
  _sa_existing="$(_source__records "${_sa_file}")" || return 1
  while IFS='	' read -r _sa_nr _sa_old _sa_attrs; do
    test -n "${_sa_nr}" || continue
    _sa_old="$(_source__canonical "${_sa_old}")" || return 1
    _sa_known="${_sa_known}${_sa_old}
"
  done <<EOF
${_sa_existing}
EOF

  _sa_additions="" _sa_path="" _sa_seq="" _sa_prefix="" _sa_prefix_key=prefix
  for _sa_operand; do
    case "${_sa_operand}" in
      sequence=* | s=* | priority=*) _sa_seq="${_sa_operand#*=}" ;;
      prefix=* | P=*) _sa_prefix="${_sa_operand#*=}" _sa_prefix_key=prefix ;;
      as=* | a=*) _sa_prefix="${_sa_operand#*=}" _sa_prefix_key=as ;;
      *)
        if test -n "${_sa_path}"; then
          _source__queue_entry || return 1
          _sa_seq="" _sa_prefix="" _sa_prefix_key=prefix
        fi
        case "${_sa_operand}" in
          path=* | p=*) _sa_path="${_sa_operand#*=}" ;;
          *=*)
            log__err "Unknown attribute: ${_sa_operand}"
            return 1
            ;;
          *) _sa_path="${_sa_operand}" ;;
        esac
        if test -z "${_sa_path}"; then
          log__err "Empty source directory path"
          return 1
        fi
        ;;
    esac
  done
  if test -z "${_sa_path}"; then
    log__err "shimmer dir add requires a source directory"
    return 1
  fi
  _source__queue_entry || return 1
  test -n "${_sa_additions}" || return 0

  mkdir -p "${_sa_file%/*}" || return 1
  _sa_tmp="$(mktemp "${_sa_file}.tmp.XXXXXX")" || return 1
  trap 'rm -f "${_sa_tmp}"' EXIT
  trap 'exit 1' HUP INT TERM
  if test -f "${_sa_file}" && _source__is_declarative "${_sa_file}"; then
    SHIMMER_SOURCE_ADDITIONS="${_sa_additions}" awk '
      { lines[NR] = $0 }
      /^[ \t]*\[/ {
        if (tolower($0) ~ /^[ \t]*\[sources\]([ \t]*(#.*)?)$/ && !start) start = NR
      }
      END {
        if (!start) printf "[sources]\n%s", ENVIRON["SHIMMER_SOURCE_ADDITIONS"]
        for (i = 1; i <= NR; i++) {
          print lines[i]
          if (i == start) printf "%s", ENVIRON["SHIMMER_SOURCE_ADDITIONS"]
        }
      }
    ' "${_sa_file}" >"${_sa_tmp}" || return 1
  else
    {
      printf '[sources]\n'
      if test -f "${_sa_file}"; then
        while IFS= read -r _sa_line || test -n "${_sa_line}"; do
          _sa_trim="${_sa_line#"${_sa_line%%[![:space:]]*}"}"
          _sa_trim="${_sa_trim%"${_sa_trim##*[![:space:]]}"}"
          case "${_sa_trim}" in
            "" | "#"*) printf '%s\n' "${_sa_line}" ;;
            *)
              _sa_value="$(_source__format_value "${_sa_trim}")" || return 1
              printf 'path=%s\n' "${_sa_value}"
              ;;
          esac
        done <"${_sa_file}"
      fi
      printf '%s' "${_sa_additions}"
    } >"${_sa_tmp}" || return 1
  fi
  mv -f "${_sa_tmp}" "${_sa_file}"
)

# @description Removes exact canonical matches without changing unrelated entries.
# @arg $1 string Registry path or empty for default
# @arg $@ string Directory paths to remove
source__remove() (
  _sd_file="${1:-}"
  shift
  if test -z "${_sd_file}"; then _sd_file="$(source__file_path)" || return 1; fi
  _sd_paths='
'
  for _sd_operand; do
    _sd_canon="$(_source__canonical "${_sd_operand}")" || return 1
    _sd_paths="${_sd_paths}${_sd_canon}
"
  done
  _sd_entries="$(_source__records "${_sd_file}")" || return 1
  _sd_drop=""
  while IFS='	' read -r _sd_nr _sd_path _sd_attrs; do
    test -n "${_sd_nr}" || continue
    _sd_canon="$(_source__canonical "${_sd_path}")" || return 1
    case "${_sd_paths}" in
      *"
${_sd_canon}
"*) _sd_drop="${_sd_drop} ${_sd_nr}" ;;
    esac
  done <<EOF
${_sd_entries}
EOF
  if test -z "${_sd_drop}"; then
    log__warn "No matching source directories were registered."
    return 0
  fi
  _sd_tmp="$(mktemp "${_sd_file}.tmp.XXXXXX")" || return 1
  trap 'rm -f "${_sd_tmp}"' EXIT
  trap 'exit 1' HUP INT TERM
  awk -v drop="${_sd_drop}" '
    BEGIN { n = split(drop, items, " "); for (i = 1; i <= n; i++) skip[items[i]] = 1 }
    !(NR in skip)
  ' "${_sd_file}" >"${_sd_tmp}" || return 1
  mv -f "${_sd_tmp}" "${_sd_file}"
)

# @description Prints configured sources and their attributes.
# @arg $1 string Optional registry override
source__list() {
  source__read "${1:-}" || return 1
  if test -z "${SOURCE__ACTIVE_SOURCES}"; then
    printf 'No sources configured.\n'
    return 0
  fi
  while IFS='	' read -r _sl_src _sl_seq _sl_prefix _sl_custom; do
    test -n "${_sl_src}" || continue
    printf '%s (sequence=%s, prefix=%s)\n' "${_sl_src}" "${_sl_seq}" "${_sl_prefix}"
  done <<EOF
${SOURCE__ACTIVE_SOURCES}
EOF
}
