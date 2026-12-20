#!/usr/bin/env bats

load ../../test_helper

setup() {
  common_setup
  source "${REPO_ROOT}/lib/log.sh"
  source "${REPO_ROOT}/lib/opts.sh"
}

@test "opts__normalize defaults to apply mode and standard directories" {
  opts__normalize
  [ "$CMD__MODE" = "apply" ]
  [ "$CMD__TARGET_DIR" = "${TEST_DIR}/home/.local" ]
  [ "$CMD__STATE_DIR" = "${TEST_DIR}/home/.local/state" ]
  [ "$CMD__MAX_CKSUM" = "1048576" ]
  [ "$CMD__CATEGORIES" = "bin profile.d" ]
}

@test "opts__normalize parses leading mode verb and aliases" {
  opts__normalize remove bin
  [ "$CMD__MODE" = "remove" ]
  [ "$CMD__CATEGORIES" = "bin" ]

  opts__normalize rm
  [ "$CMD__MODE" = "remove" ]

  opts__normalize r
  [ "$CMD__MODE" = "remove" ]

  opts__normalize cksum
  [ "$CMD__MODE" = "cksum" ]

  opts__normalize snapshot
  [ "$CMD__MODE" = "cksum" ]

  opts__normalize list
  [ "$CMD__MODE" = "list" ]

  opts__normalize ls
  [ "$CMD__MODE" = "list" ]

  opts__normalize l
  [ "$CMD__MODE" = "list" ]
}

@test "opts__normalize parses flag options with equal sign and spaces" {
  opts__normalize --mode=remove --target-dir=/tmp/tgt --max-cksum=500000 bin
  [ "$CMD__MODE" = "remove" ]
  [ "$CMD__TARGET_DIR" = "/tmp/tgt" ]
  [ "$CMD__MAX_CKSUM" = "500000" ]
  [ "$CMD__CATEGORIES" = "bin" ]

  opts__normalize -m cksum -t /tmp/other -s /tmp/src profile.d
  [ "$CMD__MODE" = "cksum" ]
  [ "$CMD__TARGET_DIR" = "/tmp/other" ]
  [ "$CMD__SOURCE_DIR" = "/tmp/src" ]
  [ "$CMD__CATEGORIES" = "profile.d" ]
}

@test "opts__normalize stops option parsing on first non-option category" {
  opts__normalize bin --mode=remove
  [ "$CMD__MODE" = "apply" ]
  [ "$CMD__CATEGORIES" = "bin --mode=remove" ]
}

@test "opts__normalize parses dir subcommands and aliases" {
  opts__normalize dir add /path/to/one /path/to/two
  [ "$CMD__MODE" = "dir" ]
  [ "$CMD__DIR_ACTION" = "add" ]
  [ "$CMD__DIR_ARGS" = "/path/to/one /path/to/two" ]

  opts__normalize dir a /path/to/one
  [ "$CMD__MODE" = "dir" ]
  [ "$CMD__DIR_ACTION" = "add" ]
  [ "$CMD__DIR_ARGS" = "/path/to/one" ]

  opts__normalize dir rm /path/to/one
  [ "$CMD__MODE" = "dir" ]
  [ "$CMD__DIR_ACTION" = "remove" ]
  [ "$CMD__DIR_ARGS" = "/path/to/one" ]

  opts__normalize dir r /path/to/one
  [ "$CMD__MODE" = "dir" ]
  [ "$CMD__DIR_ACTION" = "remove" ]

  opts__normalize dir remove /path/to/one
  [ "$CMD__MODE" = "dir" ]
  [ "$CMD__DIR_ACTION" = "remove" ]

  opts__normalize dir list
  [ "$CMD__MODE" = "list" ]
  [ "$CMD__DIR_ACTION" = "list" ]

  opts__normalize dir ls
  [ "$CMD__MODE" = "list" ]

  opts__normalize dir l
  [ "$CMD__MODE" = "list" ]

  opts__normalize dir
  [ "$CMD__MODE" = "list" ]
  [ "$CMD__DIR_ACTION" = "list" ]
}

@test "opts__normalize parses --mode=dir with subcommands and flags" {
  opts__normalize --mode=dir add /path/to/one
  [ "$CMD__MODE" = "dir" ]
  [ "$CMD__DIR_ACTION" = "add" ]
  [ "$CMD__DIR_REST" = "'/path/to/one'" ]

  opts__normalize -m dir rm /path/to/one
  [ "$CMD__MODE" = "dir" ]
  [ "$CMD__DIR_ACTION" = "remove" ]
  [ "$CMD__DIR_REST" = "'/path/to/one'" ]

  opts__normalize --mode=dir list
  [ "$CMD__MODE" = "list" ]
  [ "$CMD__DIR_ACTION" = "list" ]

  opts__normalize --mode=dir
  [ "$CMD__MODE" = "list" ]
  [ "$CMD__DIR_ACTION" = "list" ]
}

@test "opts__normalize preserves spaces and quotes in CMD__DIR_REST" {
  opts__normalize dir add "/path with spaces/tool" prefix=my-pkg
  [ "$CMD__MODE" = "dir" ]
  [ "$CMD__DIR_ACTION" = "add" ]
  eval "set -- ${CMD__DIR_REST}"
  [ "$#" -eq 2 ]
  [ "$1" = "/path with spaces/tool" ]
  [ "$2" = "prefix=my-pkg" ]
}

@test "opts__normalize accepts category operand even if matching directory exists" {
  mkdir -p "${TEST_DIR}/share"
  cd "${TEST_DIR}"
  opts__normalize share
  [ "$CMD__MODE" = "apply" ]
  [ "$CMD__CATEGORIES" = "share" ]
}

@test "opts__normalize rejects bare positional directory operands" {
  run opts__normalize /path/to/dir
  [ "$status" -ne 0 ]
  [[ "$output" =~ "Positional directory arguments are not supported. Did you mean: shimmer dir add /path/to/dir?" ]]

  run opts__normalize ./my-dir
  [ "$status" -ne 0 ]
  [[ "$output" =~ "Positional directory arguments are not supported. Did you mean: shimmer dir add ./my-dir?" ]]

  run opts__normalize ~/my-tools
  [ "$status" -ne 0 ]
  [[ "$output" =~ "Positional directory arguments are not supported. Did you mean: shimmer dir add" ]]
}

@test "opts__normalize parses refactor mode and flags" {
  opts__normalize refactor --as=my-tools --bin=/path/t1,/path/t2 --profile=/path/env.sh
  [ "$CMD__MODE" = "refactor" ]
  [ "$CMD__REFACTOR_AS" = "my-tools" ]
  [ "$CMD__REFACTOR_BIN" = "/path/t1,/path/t2" ]
  [ "$CMD__REFACTOR_PROFILE" = "/path/env.sh" ]

  opts__normalize refactor -a custom-pkg -b /tool1 -b /tool2:my-tool -p /p1
  [ "$CMD__MODE" = "refactor" ]
  [ "$CMD__REFACTOR_AS" = "custom-pkg" ]
  [ "$CMD__REFACTOR_BIN" = "/tool1,/tool2:my-tool" ]
  [ "$CMD__REFACTOR_PROFILE" = "/p1" ]
}

@test "opts__normalize infers refactor namespace when --as is omitted" {
  opts__normalize refactor --bin=/some/custom/dir/tool1
  [ "$CMD__MODE" = "refactor" ]
  # Since we are running inside git repo, it infers git repo name or parent dir
  [ -n "$CMD__REFACTOR_AS" ]
}

@test "opts__show_help displays usage and exits 0" {
  run --separate-stderr opts__show_help
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Usage: shimmer" ]]
  [[ "$output" =~ "-V, --version" ]]
  [[ "$output" =~ "profile-load [FILTER...]" ]]
  [[ "$output" == *". <(/path/to/shimmer profile-load)"* ]]
  [[ "$output" == *'eval "$(/path/to/shimmer profile-load)"'* ]]
  [[ "$output" =~ "Session Integrity Modes" ]]
  [[ "$output" =~ "Startup Debugging & Profiling" ]]
  [[ "$output" != *"auto-update  Re-cksum"* ]]
}

@test "opts__normalize parses profile-load mode and preserves filter operands verbatim" {
  mkdir -p "${TEST_DIR}/globdir"
  touch "${TEST_DIR}/globdir/alias-file"
  cd "${TEST_DIR}/globdir"

  opts__normalize profile-load 00 '*alias*' 'my file*' foo/bar
  [ "$CMD__MODE" = "profile-load" ]
  eval "set -- ${CMD__PROFILE_FILTERS}"
  [ "$#" -eq 4 ]
  [ "$1" = "00" ]
  [ "$2" = "*alias*" ]
  [ "$3" = "my file*" ]
  [ "$4" = "foo/bar" ]

  opts__normalize --mode=profile-load --state-dir=/tmp/custom-state 10
  [ "$CMD__MODE" = "profile-load" ]
  [ "$CMD__STATE_DIR" = "/tmp/custom-state" ]
  eval "set -- ${CMD__PROFILE_FILTERS}"
  [ "$#" -eq 1 ]
  [ "$1" = "10" ]
}

@test "opts__show_version prints dev fallback or SHIMMER_VERSION" {
  unset SHIMMER_VERSION
  run --separate-stderr opts__show_version
  [ "$status" -eq 0 ]
  [ "$output" = "shimmer dev" ]
  [ -z "$stderr" ]

  SHIMMER_VERSION="1.202612.0" run --separate-stderr opts__show_version
  [ "$status" -eq 0 ]
  [ "$output" = "shimmer 1.202612.0" ]
  [ -z "$stderr" ]
}

@test "opts__normalize handles --version and -V flags" {
  SHIMMER_VERSION="1.202612.0" run --separate-stderr opts__normalize --version
  [ "$status" -eq 0 ]
  [ "$output" = "shimmer 1.202612.0" ]
  [ -z "$stderr" ]

  SHIMMER_VERSION="1.202612.0" run --separate-stderr opts__normalize -V
  [ "$status" -eq 0 ]
  [ "$output" = "shimmer 1.202612.0" ]
  [ -z "$stderr" ]
}

@test "opts__normalize sets CMD__SOURCE_DIR_EXPLICIT only for explicit source overrides" {
  opts__normalize
  [ "$CMD__SOURCE_DIR_EXPLICIT" -eq 0 ]

  opts__normalize --source-dir=/tmp/explicit-src
  [ "$CMD__SOURCE_DIR_EXPLICIT" -eq 1 ]
  [ "$CMD__SOURCE_DIR" = "/tmp/explicit-src" ]

  SHIMMER_SOURCE_DIR="/tmp/env-src" opts__normalize
  [ "$CMD__SOURCE_DIR_EXPLICIT" -eq 1 ]
  [ "$CMD__SOURCE_DIR" = "/tmp/env-src" ]
}
