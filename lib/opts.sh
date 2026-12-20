# shellcheck shell=sh disable=SC2034,SC2004

# @name opts
# @brief Command-line option parsing and configuration normalization module.
# @description Declares getoptions specifications, parses dual flag options,
# normalizes modal verbs and aliases, and resolves configuration defaults.

CMD__MODE=""
CMD__DIR_ACTION=""
CMD__DIR_ARGS=""
CMD__DIR_REST=""
CMD__PROFILE_FILTERS=""
CMD__SOURCE_DIR=""
CMD__SOURCE_DIR_EXPLICIT=0
CMD__TARGET_DIR=""
CMD__STATE_DIR=""
CMD__MAX_CKSUM=""
CMD__CATEGORIES=""
CMD__REFACTOR_AS=""
CMD__REFACTOR_BIN=""
CMD__REFACTOR_PROFILE=""

# @description Emits complete usage documentation to stdout.
# @return 0
opts__show_help() {
  cat <<'HELP_EOF'
Usage: shimmer [OPTIONS] [COMMAND] [CATEGORIES...]

A lightweight, POSIX-compliant shim and relative symlink manager.

Commands:
  apply                Scan packages and create relative symlinks (default).
  cksum                Compile session manifest without modifying links.
  remove               Prune symlinks owned by configured sources (aliases: rm, r).
  list                 Show configured sources and package directories (aliases: ls, l).
  profile-load [FILTER...]
                       Verify session manifest and emit POSIX profile sourcing
                       statements. Plain filters match prefixes; glob filters
                       (*, ?, [) match profile link basenames verbatim.
  refactor             Build relative symlink overlay for external directories.
                       Accepts --as=<name>, --bin=<files...>, --profile=<files...>.
  dir add <path>...    Register persistent source directory in sources.list.
                       Supports sequence=<int> (default 50) and prefix=<str> (or as=<str>).
  dir rm <path>...     Remove source directory from sources.list (aliases: remove, r).
  dir list             List configured source directories (alias to shimmer list).

Options:
  --mode=<mode>        Operation mode: apply, cksum, remove, list, profile-load,
                       refactor, or dir.
  --source-dir=<path>  Root directory containing package subtrees.
                       (Default: auto-resolved via sources.list or bin/..)
  --target-dir=<path>  Destination root prefix where links are created.
                       (Default: ~/.local, Env: SHIMMER_TARGET, LOCAL_PREFIX, TARGET_DIR)
  --state-dir=<path>   Directory used for state and lock files.
                       (Default: ~/.local/state, Env: XDG_STATE_HOME)
  --max-cksum=<bytes>  Maximum file size (in bytes) to compute content checksum.
                       (Default: 1048576, Env: SHIMMER_MAX_CKSUM)
  -a, --as=<name>      Overlay identity namespace for refactor mode.
  -b, --bin=<files>    Binary files or directories to link into overlay bin/.
  -p, --profile=<files> Profile scripts or directories to link into overlay profile.d/.
  -V, --version        Display shimmer version and exit.
  -h, --help           Display this help text and exit.

Positional Arguments:
  CATEGORIES...        Subdirectory categories to process (e.g. bin profile.d).
                       (Default: bin profile.d, Env: SHIMMER_CATEGORIES)

Session Manifest & Shell Startup:
  `shimmer` compiles a tamper-evident session manifest at:
    ${SHIMMER_MANIFEST_DIR:-<state-dir>/shimmer}/manifest.tsv
  Source it in your shell startup file:
    . <(/path/to/shimmer profile-load)          # Bash 4+, Zsh, ksh93
    eval "$(/path/to/shimmer profile-load)"     # POSIX sh, dash, mksh, yash, Bash 3.2
  Quote wildcard filter arguments (e.g. '*alias*') so the calling shell does
  not expand them before shimmer receives them.
  Only embedded-checksum `#shimmer-manifest-v1` manifests are accepted; run
  `shimmer cksum` to regenerate legacy sidecar manifests.

Session Integrity Modes (Env: SHIMMER_INTEGRITY_MODE):
  halt         Abort session sourcing immediately on any cksum mismatch.
  skip         Skip loading modified scripts; load verified scripts.
  warn         Load scripts anyway and display warning summary (default).
  (Retired `auto-update` emits a stderr warning and degrades to `warn`.)

Startup Debugging & Profiling (Env: SHIMMER_DEBUG_MODE):
  timed     Print single-line timing telemetry for each sourced script:
              [<elapsed>] [<abbrev_cksum>] <relative_path>
            followed by an overall summary:
              [<cksum_elapsed> cksum] [<load_elapsed load] [<total_elapsed> total]
  paused    Interactive step-debugger: prints timing telemetry and
            prompts 'continue paused? [Y] ' before loading each
            script. Press [Enter] or 'Y' to continue, or any other
            key to cancel.

Examples:
  shimmer                         # Apply default categories (bin profile.d)
  shimmer bin                     # Apply only bin category
  shimmer remove                  # Remove all links owned by this repository
  shimmer remove bin              # Remove only bin links
  shimmer cksum                   # Recompile manifest.tsv without modifying links
  shimmer profile-load            # Emit sourcing statements for verified profiles
  shimmer profile-load 00 '*alias*' # Filter profiles by prefix or glob
  shimmer --target-dir=/opt/tools # Link into custom target prefix
HELP_EOF
}

# @description Emits the shimmer version string to stdout.
# @return 0
opts__show_version() {
  printf 'shimmer %s\n' "${SHIMMER_VERSION:-dev}"
}

# Generated by getoptions (BEGIN)
# URL: https://github.com/ko1nksm/getoptions (v3.3.2)
OPT_MODE=''
OPT_SOURCE_DIR=''
OPT_TARGET_DIR=''
OPT_STATE_DIR=''
OPT_MAX_CKSUM=''
OPT_AS=''
OPT_BIN=''
OPT_PROFILE=''
REST=''
opts__parse() {
  OPTIND=$(($# + 1))
  while OPTARG= && [ "${REST}" != x ] && [ $# -gt 0 ]; do
    case $1 in
      --?*=*)
        OPTARG=$1
        shift
        eval 'set -- "${OPTARG%%\=*}" "${OPTARG#*\=}"' ${1+'"$@"'}
        ;;
      --no-* | --without-*) unset OPTARG ;;
      -[mstabp]?*)
        OPTARG=$1
        shift
        eval 'set -- "${OPTARG%"${OPTARG#??}"}" "${OPTARG#??}"' ${1+'"$@"'}
        ;;
      -[hV]?*)
        OPTARG=$1
        shift
        eval 'set -- "${OPTARG%"${OPTARG#??}"}" -"${OPTARG#??}"' ${1+'"$@"'}
        case $2 in --*) set -- "$1" unknown "$2" && REST=x ;; esac
        OPTARG=
        ;;
    esac
    case $1 in
      '-m' | '--mode')
        [ $# -le 1 ] && set "required" "$1" && break
        OPTARG=$2
        case ${OPTARG} in apply | cksum | snapshot | remove | rm | r | list | ls | l | dir | refactor | profile-load) ;;
          *) set "pattern:apply | cksum | snapshot | remove | rm | r | list | ls | l | dir | refactor | profile-load" "$1" && break ;;
        esac
        OPT_MODE="${OPTARG}"
        shift
        ;;
      '-s' | '--source-dir')
        [ $# -le 1 ] && set "required" "$1" && break
        OPTARG=$2
        OPT_SOURCE_DIR="${OPTARG}"
        shift
        ;;
      '-t' | '--target-dir')
        [ $# -le 1 ] && set "required" "$1" && break
        OPTARG=$2
        OPT_TARGET_DIR="${OPTARG}"
        shift
        ;;
      '--state-dir')
        [ $# -le 1 ] && set "required" "$1" && break
        OPTARG=$2
        OPT_STATE_DIR="${OPTARG}"
        shift
        ;;
      '-c' | '--max-cksum' | '--max-hash')
        [ $# -le 1 ] && set "required" "$1" && break
        OPTARG=$2
        OPT_MAX_CKSUM="${OPTARG}"
        shift
        ;;
      '-a' | '--as')
        [ $# -le 1 ] && set "required" "$1" && break
        OPTARG=$2
        OPT_AS="${OPTARG}"
        shift
        ;;
      '-b' | '--bin')
        [ $# -le 1 ] && set "required" "$1" && break
        OPTARG=$2
        if test -n "${OPT_BIN}"; then
          OPT_BIN="${OPT_BIN},${OPTARG}"
        else
          OPT_BIN="${OPTARG}"
        fi
        shift
        ;;
      '-p' | '--profile')
        [ $# -le 1 ] && set "required" "$1" && break
        OPTARG=$2
        if test -n "${OPT_PROFILE}"; then
          OPT_PROFILE="${OPT_PROFILE},${OPTARG}"
        else
          OPT_PROFILE="${OPTARG}"
        fi
        shift
        ;;
      '-V' | '--version')
        opts__show_version
        exit 0
        ;;
      '-h' | '--help')
        opts__show_help
        exit 0
        ;;
      --)
        shift
        while [ $# -gt 0 ]; do
          REST="${REST} \"\${$((${OPTIND} - $#))}\""
          shift
        done
        break
        ;;
      [-]?*)
        set "unknown" "$1"
        break
        ;;
      *)
        while [ $# -gt 0 ]; do
          REST="${REST} \"\${$((${OPTIND} - $#))}\""
          shift
        done
        break
        ;;
    esac
    shift
  done
  [ $# -eq 0 ] && {
    OPTIND=1
    unset OPTARG
    return 0
  }
  case $1 in
    unknown) set "Unrecognized option: $2" "$@" ;;
    noarg) set "Does not allow an argument: $2" "$@" ;;
    required) set "Requires an argument: $2" "$@" ;;
    pattern:*) set "Does not match the pattern (${1#*:}): $2" "$@" ;;
    notcmd) set "Not a command: $2" "$@" ;;
    *) set "Validation error ($1): $2" "$@" ;;
  esac
  printf 'shimmer: %s\n' "$1" >&2
  return 1
}
# Generated by getoptions (END)

_opts__parse_dir_action() {
  case "${1:-}" in
    add | a) CMD__DIR_ACTION="add" ;;
    remove | rm | r) CMD__DIR_ACTION="remove" ;;
    list | ls | l) CMD__DIR_ACTION="list" ;;
    *)
      log__err "Unknown dir subcommand: $1. Available: add, rm, list"
      return 1
      ;;
  esac
}

# @description Normalizes CLI flags, leading mode verbs, aliases, and defaults.
# @arg $@ Arguments passed from command line
# @return 0 on success, non-zero on error
opts__normalize() {
  OPT_MODE=""
  OPT_SOURCE_DIR=""
  OPT_TARGET_DIR=""
  OPT_STATE_DIR=""
  OPT_MAX_CKSUM=""
  OPT_AS=""
  OPT_BIN=""
  OPT_PROFILE=""
  REST=""

  CMD__MODE=""
  CMD__DIR_ACTION=""
  CMD__DIR_ARGS=""
  CMD__DIR_REST=""
  CMD__PROFILE_FILTERS=""
  CMD__REFACTOR_AS=""
  CMD__REFACTOR_BIN=""
  CMD__REFACTOR_PROFILE=""
  CMD__SOURCE_DIR_EXPLICIT=0

  _leading_mode=""
  if test $# -gt 0; then
    case "$1" in
      apply | cksum | snapshot | remove | rm | r | list | ls | l | refactor | profile-load)
        _leading_mode="$1"
        shift
        ;;
      dir)
        _leading_mode="dir"
        shift
        if test $# -gt 0; then
          _opts__parse_dir_action "$1" || return 1
          shift
        else
          CMD__DIR_ACTION="list"
        fi
        ;;
    esac
  fi

  opts__parse "$@" || return 1
  eval "set -- ${REST}"

  # Mode resolution and aliasing
  _raw_mode="${_leading_mode:-${OPT_MODE:-${SHIMMER_MODE:-apply}}}"
  case "${_raw_mode}" in
    remove | rm | r) CMD__MODE="remove" ;;
    cksum | snapshot) CMD__MODE="cksum" ;;
    list | ls | l) CMD__MODE="list" ;;
    profile-load) CMD__MODE="profile-load" ;;
    refactor) CMD__MODE="refactor" ;;
    dir)
      if test -z "${CMD__DIR_ACTION}"; then
        if test $# -gt 0; then
          _opts__parse_dir_action "$1" || return 1
          shift
        else
          CMD__DIR_ACTION="list"
        fi
      fi
      if test "${CMD__DIR_ACTION}" = "list"; then
        CMD__MODE="list"
      else
        CMD__MODE="dir"
      fi
      ;;
    apply | *) CMD__MODE="apply" ;;
  esac

  # If dir mode, collect remaining args safely
  if test "${CMD__MODE}" = "dir"; then
    CMD__DIR_ARGS="$*"
    CMD__DIR_REST=""
    while test $# -gt 0; do
      _escaped="$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
      CMD__DIR_REST="${CMD__DIR_REST:+${CMD__DIR_REST} }'${_escaped}'"
      shift
    done
  fi

  # If profile-load mode, collect filter operands verbatim without globbing
  if test "${CMD__MODE}" = "profile-load"; then
    CMD__PROFILE_FILTERS=""
    while test $# -gt 0; do
      _escaped="$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
      CMD__PROFILE_FILTERS="${CMD__PROFILE_FILTERS:+${CMD__PROFILE_FILTERS} }'${_escaped}'"
      shift
    done
  fi

  # If refactor mode, assign refactor variables and infer --as if missing
  if test "${CMD__MODE}" = "refactor"; then
    CMD__REFACTOR_AS="${OPT_AS}"
    CMD__REFACTOR_BIN="${OPT_BIN}"
    CMD__REFACTOR_PROFILE="${OPT_PROFILE}"

    # Also support positional arguments or as=<val> if passed
    for _arg in "$@"; do
      case "${_arg}" in
        as=* | a=*)
          CMD__REFACTOR_AS="${_arg#*=}"
          ;;
        bin=* | b=*)
          if test -n "${CMD__REFACTOR_BIN}"; then
            CMD__REFACTOR_BIN="${CMD__REFACTOR_BIN},${_arg#*=}"
          else
            CMD__REFACTOR_BIN="${_arg#*=}"
          fi
          ;;
        profile=* | p=*)
          if test -n "${CMD__REFACTOR_PROFILE}"; then
            CMD__REFACTOR_PROFILE="${CMD__REFACTOR_PROFILE},${_arg#*=}"
          else
            CMD__REFACTOR_PROFILE="${_arg#*=}"
          fi
          ;;
      esac
    done

    # Namespace inference when --as is omitted
    if test -z "${CMD__REFACTOR_AS}"; then
      # Check if git repo
      _git_root=""
      if command -v git >/dev/null 2>&1; then
        _git_root="$(git rev-parse --show-toplevel 2>/dev/null || true)"
      fi
      if test -n "${_git_root}"; then
        CMD__REFACTOR_AS="$(basename "${_git_root}")"
      else
        # Infer from the first item passed in bin or profile
        _first_item="${CMD__REFACTOR_BIN%%,*}"
        test -n "${_first_item}" || _first_item="${CMD__REFACTOR_PROFILE%%,*}"
        _first_path="${_first_item%%:*}"
        if test -n "${_first_path}"; then
          _parent="${_first_path%/*}"
          if test -n "${_parent}" && test "${_parent}" != "${_first_path}" && test "${_parent}" != "." && test "${_parent}" != "/"; then
            CMD__REFACTOR_AS="${_parent##*/}"
          else
            CMD__REFACTOR_AS="$(basename "${PWD}")"
          fi
        else
          CMD__REFACTOR_AS="$(basename "${PWD}")"
        fi
      fi
    fi
  fi

  # Target directory resolution
  CMD__TARGET_DIR="${OPT_TARGET_DIR:-${SHIMMER_TARGET:-${LOCAL_PREFIX:-${TARGET_DIR:-${HOME}/.local}}}}"

  # State directory resolution
  CMD__STATE_DIR="${OPT_STATE_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}}"

  # Max cksum resolution
  CMD__MAX_CKSUM="${OPT_MAX_CKSUM:-${SHIMMER_MAX_CKSUM:-${SHIMMER_MAX_HASH:-1048576}}}"

  # Source directory resolution
  if test -n "${OPT_SOURCE_DIR}"; then
    CMD__SOURCE_DIR="${OPT_SOURCE_DIR}"
    CMD__SOURCE_DIR_EXPLICIT=1
  elif test -n "${SHIMMER_SOURCE_DIR:-}"; then
    CMD__SOURCE_DIR="${SHIMMER_SOURCE_DIR}"
    CMD__SOURCE_DIR_EXPLICIT=1
  else
    # Auto-resolve from script location or current directory
    CMD__SOURCE_DIR_EXPLICIT=0
    _this="$(realpath "$0" 2>/dev/null || pwd -P)"
    case "${_this}" in
      */bin/shimmer)
        CMD__SOURCE_DIR="$(cd "${_this%/*}/.." && pwd -P)"
        ;;
      *)
        CMD__SOURCE_DIR="${PWD}"
        ;;
    esac
  fi

  # Categories resolution (if not in dir, refactor, or profile-load mode)
  if test "${CMD__MODE}" != "dir" && test "${CMD__MODE}" != "refactor" && test "${CMD__MODE}" != "profile-load"; then
    # Check for bare positional directory arguments
    for _arg in "$@"; do
      case "${_arg}" in
        /* | ./* | ../* | '~'/*)
          log__err "Positional directory arguments are not supported. Did you mean: shimmer dir add ${_arg}?"
          return 1
          ;;
      esac
    done

    if test $# -gt 0; then
      CMD__CATEGORIES="$*"
    elif test -n "${SHIMMER_CATEGORIES:-}"; then
      CMD__CATEGORIES="${SHIMMER_CATEGORIES}"
    elif test -n "${SHIMMER_SUBDIRS:-}"; then
      CMD__CATEGORIES="${SHIMMER_SUBDIRS}"
    else
      CMD__CATEGORIES="bin profile.d"
    fi
  fi

  return 0
}
