#!/usr/bin/env bats

load ../../test_helper

setup() {
  source "${REPO_ROOT}/lib/log.sh"
}

@test "log__msg outputs ISO-8601 structured diagnostics to stderr" {
  run --separate-stderr log__msg "DEBUG" "Test diagnostic message" "log.sh" "test_func" "42"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [[ "$stderr" =~ \[[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\]\ \[DEBUG\]\ \[log\.sh:test_func:42\]\ Test\ diagnostic\ message ]]
}

@test "log__warn outputs plain-text warning to stderr with status 0" {
  run --separate-stderr log__warn "warning notice"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$stderr" = "shimmer: warning notice" ]
}

@test "log__err outputs plain-text error to stderr with non-zero status" {
  run --separate-stderr log__err "critical error occurred"
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [ "$stderr" = "shimmer: critical error occurred" ]
}
