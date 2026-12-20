#!/usr/bin/env bats

load ../test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "internal binary collision links both instances with package prefix and warns" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  run --separate-stderr ./bin/shimmer bin
  [ "$status" -eq 0 ]

  # Colliding binary bar-thang
  [ ! -e "${TEST_DIR}/target/bin/bar-thang" ]
  [ -L "${TEST_DIR}/target/bin/bar--bar-thang" ]
  [ -L "${TEST_DIR}/target/bin/zee--bar-thang" ]

  # Warning output
  [[ "$stderr" =~ "Found multiple bin/bar-thang sources beneath" ]]
  [[ "$stderr" =~ "bar--bar-thang zee--bar-thang" ]]
}

@test "external regular file is preserved and package link gets prefix with warning" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  mkdir -p "${TARGET_DIR}/bin"
  printf 'external\n' > "${TARGET_DIR}/bin/foo-thang"

  run --separate-stderr ./bin/shimmer bin
  [ "$status" -eq 0 ]

  # Preserved regular file
  [ -f "${TARGET_DIR}/bin/foo-thang" ]
  [ "$(cat "${TARGET_DIR}/bin/foo-thang")" = "external" ]

  # Prefixed symlink
  [ -L "${TARGET_DIR}/bin/foo--foo-thang" ]

  # Warning output
  [[ "$stderr" == *"Found multiple bin/foo-thang sources beneath"* ]]
  [[ "$stderr" == *"(external)"* ]]
  [[ "$stderr" == *"linked source as foo--foo-thang"* ]]
}

@test "external symlink is preserved and package link gets prefix" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  mkdir -p "${TARGET_DIR}/bin" "${TEST_DIR}/outside"
  touch "${TEST_DIR}/outside/unrelated"
  ln -s "${TEST_DIR}/outside/unrelated" "${TARGET_DIR}/bin/foo-thang"

  run --separate-stderr ./bin/shimmer bin
  [ "$status" -eq 0 ]

  # External symlink pointing outside SOURCE_DIR is preserved
  [ -L "${TARGET_DIR}/bin/foo-thang" ]
  target_link="$(readlink "${TARGET_DIR}/bin/foo-thang")"
  [ "$target_link" = "${TEST_DIR}/outside/unrelated" ]

  # Prefixed symlink created
  [ -L "${TARGET_DIR}/bin/foo--foo-thang" ]
}

@test "an occupied fallback leaves all target categories unchanged" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  mkdir -p "${TARGET_DIR}/bin" "${TARGET_DIR}/profile.d"
  printf 'external\n' > "${TARGET_DIR}/bin/foo-thang"
  printf 'fallback\n' > "${TARGET_DIR}/bin/foo--foo-thang"
  ln -s "${SANDBOX}/foo/profile.d/some.lib" "${TARGET_DIR}/profile.d/old-name"

  run "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer profile.d bin
  [ "$status" -ne 0 ]
  [[ "$output" == *"foo--foo-thang"* ]]
  [ "$(cat "${TARGET_DIR}/bin/foo--foo-thang")" = fallback ]
  [ -L "${TARGET_DIR}/profile.d/old-name" ]
  expected_pfx="${TEST_DIR##*/}-sandbox"
  [ ! -e "${TARGET_DIR}/profile.d/50--${expected_pfx}--foo--some.lib" ]
}

@test "ambiguous final names report both sources without installing links" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  mkdir -p "${TEST_DIR}/first/pkg/bin" "${TEST_DIR}/second/pkg/bin" "${XDG_CONFIG_HOME}/shimmer"
  touch "${TEST_DIR}/first/pkg/bin/tool" "${TEST_DIR}/second/pkg/bin/tool"
  printf '[sources]\npath=%s\npath=%s\n' "${TEST_DIR}/first" "${TEST_DIR}/second" > "${XDG_CONFIG_HOME}/shimmer/sources.list"

  run "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer bin
  [ "$status" -ne 0 ]
  [[ "$output" == *"bin/pkg--tool"* ]]
  [[ "$output" == *"${TEST_DIR}/first/pkg/bin/tool"* ]]
  [[ "$output" == *"${TEST_DIR}/second/pkg/bin/tool"* ]]
  [[ "$output" == *"prefix="* ]]
  [ ! -e "${TARGET_DIR}/bin" ]
}

@test "a destination category symlink cannot redirect link reconciliation" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  mkdir -p "${TARGET_DIR}" "${TEST_DIR}/outside"
  ln -s "${TEST_DIR}/outside" "${TARGET_DIR}/bin"

  run "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer profile.d bin
  [ "$status" -ne 0 ]
  [ -L "${TARGET_DIR}/bin" ]
  [ ! -e "${TEST_DIR}/outside/foo-thang" ]
  [ ! -e "${TARGET_DIR}/profile.d" ]
}

@test "pruning preserves an unrelated dangling symlink" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  mkdir -p "${TARGET_DIR}/bin"
  ln -s "${TEST_DIR}/absent" "${TARGET_DIR}/bin/unrelated"
  ln -s "${SANDBOX}/foo/bin/absent" "${TARGET_DIR}/bin/owned-obsolete"

  run "${SHIMMER_TEST_SHELL:-sh}" ./bin/shimmer bin
  [ "$status" -eq 0 ]
  [ "$(readlink "${TARGET_DIR}/bin/unrelated")" = "${TEST_DIR}/absent" ]
  [ ! -L "${TARGET_DIR}/bin/owned-obsolete" ]
}

@test "remove mode preserves external files and symlinks" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  ./bin/shimmer apply

  mkdir -p "${TEST_DIR}/outside"
  touch "${TEST_DIR}/outside/external-script"
  ln -s "${TEST_DIR}/outside/external-script" "${TARGET_DIR}/bin/external-link"
  echo "data" > "${TARGET_DIR}/bin/regular-file"

  run ./bin/shimmer remove
  [ "$status" -eq 0 ]

  # Owned links removed
  [ ! -e "${TARGET_DIR}/bin/foo-thang" ]
  # External items preserved
  [ -L "${TARGET_DIR}/bin/external-link" ]
  [ -f "${TARGET_DIR}/bin/regular-file" ]
}

@test "internal binary collision cleans up pre-existing bare link when new package collides" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  src_a="${TEST_DIR}/src_a"
  mkdir -p "${src_a}/pkgA/bin"
  touch "${src_a}/pkgA/bin/mytool"
  chmod +x "${src_a}/pkgA/bin/mytool"

  ./bin/shimmer dir add "${src_a}"
  [ -L "${TARGET_DIR}/bin/mytool" ]
  [ ! -e "${TARGET_DIR}/bin/pkgA--mytool" ]

  # Now introduce a colliding second source with pkgB providing the same binary
  src_b="${TEST_DIR}/src_b"
  mkdir -p "${src_b}/pkgB/bin"
  touch "${src_b}/pkgB/bin/mytool"
  chmod +x "${src_b}/pkgB/bin/mytool"

  run --separate-stderr ./bin/shimmer dir add "${src_b}"
  [ "$status" -eq 0 ]

  # Bare link must be unlinked; both prefixed links must exist
  [ ! -L "${TARGET_DIR}/bin/mytool" ]
  [ -L "${TARGET_DIR}/bin/pkgA--mytool" ]
  [ -L "${TARGET_DIR}/bin/pkgB--mytool" ]
}
