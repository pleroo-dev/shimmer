#!/usr/bin/env bats

setup() {
  TEST_DIR="$(mktemp -d)"
  TEST_DIR="$(realpath "${TEST_DIR}")"
  export HOME="${TEST_DIR}/home"
  mkdir -p "${HOME}"

  # Sandbox directory containing shimmer package
  SANDBOX="${TEST_DIR}/sandbox"
  mkdir -p "${SANDBOX}/shimmer/bin"
  if [ -f "${BATS_TEST_DIRNAME}/../shimmer/bin/shimmer" ]; then
    cp "${BATS_TEST_DIRNAME}/../shimmer/bin/shimmer" "${SANDBOX}/shimmer/bin/shimmer"
  elif [ -f "${BATS_TEST_DIRNAME}/../linker/bin/linker" ]; then
    cp "${BATS_TEST_DIRNAME}/../linker/bin/linker" "${SANDBOX}/shimmer/bin/shimmer"
  fi
  chmod +x "${SANDBOX}/shimmer/bin/shimmer"

  # Create packages
  mkdir -p "${SANDBOX}/foo/bin" "${SANDBOX}/foo/profile.d"
  touch "${SANDBOX}/foo/bin/foo-thang"
  touch "${SANDBOX}/foo/profile.d/some.lib"

  mkdir -p "${SANDBOX}/bar/bin" "${SANDBOX}/bar/profile.d"
  touch "${SANDBOX}/bar/bin/bar-thang"
  touch "${SANDBOX}/bar/profile.d/some.lib"

  mkdir -p "${SANDBOX}/zee/bin" "${SANDBOX}/zee/profile.d"
  touch "${SANDBOX}/zee/bin/bar-thang"
  touch "${SANDBOX}/zee/bin/zee-thang"
  touch "${SANDBOX}/zee/profile.d/some.lib"

  # Special directories to ignore
  mkdir -p "${SANDBOX}/_ignore_dir/bin"
  touch "${SANDBOX}/_ignore_dir/bin/ignored-tool"
  mkdir -p "${SANDBOX}/.hidden_pkg/bin"
  touch "${SANDBOX}/.hidden_pkg/bin/hidden-tool"
}

teardown() {
  rm -rf "${TEST_DIR}"
}

@test "target directory defaults to HOME/.local" {
  cd "${SANDBOX}"
  unset TARGET_DIR LOCAL_PREFIX SHIMMER_TARGET
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ -d "${HOME}/.local/bin" ]
  [ -d "${HOME}/.local/profile.d" ]
}

@test "target directory respects SHIMMER_TARGET override" {
  cd "${SANDBOX}"
  export SHIMMER_TARGET="${TEST_DIR}/custom-target"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ -d "${TEST_DIR}/custom-target/bin" ]
}

@test "target directory option --target-dir overrides environment" {
  cd "${SANDBOX}"
  export SHIMMER_TARGET="${TEST_DIR}/env-target"
  run ./shimmer/bin/shimmer --target-dir="${TEST_DIR}/flag-target"
  [ "$status" -eq 0 ]
  [ -d "${TEST_DIR}/flag-target/bin" ]
}

@test "package discovery ignores hidden and leading underscore directories" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ ! -e "${TEST_DIR}/target/bin/ignored-tool" ]
  [ ! -e "${TEST_DIR}/target/bin/_ignore_dir--ignored-tool" ]
  [ ! -e "${TEST_DIR}/target/bin/hidden-tool" ]
  [ ! -e "${TEST_DIR}/target/bin/.hidden_pkg--hidden-tool" ]
}

@test "category traversal defaults to bin and profile.d" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  unset SHIMMER_CATEGORIES SHIMMER_SUBDIRS LINKER_SUBDIRS
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ -d "${TEST_DIR}/target/bin" ]
  [ -d "${TEST_DIR}/target/profile.d" ]
}

@test "category traversal respects SHIMMER_CATEGORIES environment variable" {
  cd "${SANDBOX}"
  mkdir -p "${SANDBOX}/foo/share"
  touch "${SANDBOX}/foo/share/test.txt"
  export TARGET_DIR="${TEST_DIR}/target"
  export SHIMMER_CATEGORIES="share"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ -d "${TEST_DIR}/target/share" ]
  [ ! -d "${TEST_DIR}/target/bin" ]
}

@test "category traversal positional parameters take precedence over environment" {
  cd "${SANDBOX}"
  mkdir -p "${SANDBOX}/foo/extra"
  touch "${SANDBOX}/foo/extra/data.txt"
  export TARGET_DIR="${TEST_DIR}/target"
  export SHIMMER_CATEGORIES="profile.d"
  run ./shimmer/bin/shimmer extra
  [ "$status" -eq 0 ]
  [ -d "${TEST_DIR}/target/extra" ]
  [ ! -d "${TEST_DIR}/target/profile.d" ]
}

@test "profile.d symlinks are always prefixed with package name" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ -L "${TEST_DIR}/target/profile.d/foo--some.lib" ]
  [ -L "${TEST_DIR}/target/profile.d/bar--some.lib" ]
  [ -L "${TEST_DIR}/target/profile.d/zee--some.lib" ]
  [ ! -e "${TEST_DIR}/target/profile.d/some.lib" ]
}

@test "bin symlinks create unprefixed links for unique tools and namespaced links for collisions" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ -L "${TEST_DIR}/target/bin/foo-thang" ]
  [ -L "${TEST_DIR}/target/bin/zee-thang" ]
  [ -L "${TEST_DIR}/target/bin/bar--bar-thang" ]
  [ -L "${TEST_DIR}/target/bin/zee--bar-thang" ]
  [ ! -L "${TEST_DIR}/target/bin/bar-thang" ]
}

@test "collision outputs warning to stderr identifying collided basename and packages" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  expected="Found multiple bin/bar-thang sources beneath ${SANDBOX}(bar zee). They have been linked as bar--bar-thang zee--bar-thang."
  [[ "$output" =~ "$expected" ]]
}

@test "self-hosting path resolution and self-linking" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ -L "${TEST_DIR}/target/bin/shimmer" ]
  cd "${TEST_DIR}"
  run "${TEST_DIR}/target/bin/shimmer"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "${SANDBOX}" ]]
}

@test "preserves external regular file and links package as namespaced fallback" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  mkdir -p "${TEST_DIR}/target/bin"
  printf 'custom executable\n' > "${TEST_DIR}/target/bin/shimmer"

  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  linker_output="$output"

  [ ! -L "${TEST_DIR}/target/bin/shimmer" ]
  [ -f "${TEST_DIR}/target/bin/shimmer" ]
  content="$(cat "${TEST_DIR}/target/bin/shimmer")"
  [ "$content" = "custom executable" ]
  [ -L "${TEST_DIR}/target/bin/shimmer--shimmer" ]

  expected="Found multiple bin/shimmer sources beneath ${TEST_DIR}/target(external) and ${SANDBOX}(shimmer). Kept external bin/shimmer; linked source as shimmer--shimmer."
  [[ "$linker_output" =~ "$expected" ]]
}

@test "preserves external symlink pointing outside SOURCE_DIR and links package as namespaced fallback" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  mkdir -p "${TEST_DIR}/target/bin" "${TEST_DIR}/system-bin"
  touch "${TEST_DIR}/system-bin/foo-thang"
  ln -s "${TEST_DIR}/system-bin/foo-thang" "${TEST_DIR}/target/bin/foo-thang"

  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  linker_output="$output"

  [ -L "${TEST_DIR}/target/bin/foo-thang" ]
  link_target="$(realpath "${TEST_DIR}/target/bin/foo-thang")"
  [ "$link_target" = "${TEST_DIR}/system-bin/foo-thang" ]
  [ -L "${TEST_DIR}/target/bin/foo--foo-thang" ]

  expected="Found multiple bin/foo-thang sources beneath ${TEST_DIR}/target(external) and ${SANDBOX}(foo). Kept external bin/foo-thang; linked source as foo--foo-thang."
  [[ "$linker_output" =~ "$expected" ]]
}

@test "strict POSIX option precedence before category operands" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  run ./shimmer/bin/shimmer --mode=apply --target-dir="${TEST_DIR}/custom" bin
  [ "$status" -eq 0 ]
  [ -d "${TEST_DIR}/custom/bin" ]
  [ ! -d "${TEST_DIR}/custom/profile.d" ]
}

@test "--mode=remove prunes owned links and preserves external files and links" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  # First apply to create links
  run ./shimmer/bin/shimmer
  [ "$status" -eq 0 ]
  [ -L "${TEST_DIR}/target/bin/foo-thang" ]
  [ -L "${TEST_DIR}/target/profile.d/foo--some.lib" ]

  # Add an external regular file and external symlink
  printf 'external\n' > "${TEST_DIR}/target/bin/external-tool"
  mkdir -p "${TEST_DIR}/other"
  touch "${TEST_DIR}/other/unrelated"
  ln -s "${TEST_DIR}/other/unrelated" "${TEST_DIR}/target/bin/unrelated-link"

  # Run remove mode
  run ./shimmer/bin/shimmer --mode=remove
  [ "$status" -eq 0 ]

  # Owned links removed
  [ ! -e "${TEST_DIR}/target/bin/foo-thang" ]
  [ ! -e "${TEST_DIR}/target/profile.d/foo--some.lib" ]

  # External items preserved
  [ -f "${TEST_DIR}/target/bin/external-tool" ]
  [ -L "${TEST_DIR}/target/bin/unrelated-link" ]
}

@test "process locking prevents concurrent runs and reclaims stale locks" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  export STATE_DIR="${TEST_DIR}/state"
  mkdir -p "${STATE_DIR}"

  hash="$(printf '%s' "${SANDBOX}" | cksum | awk '{print $1}')"
  lock_file="${STATE_DIR}/shimmer-${hash}.lock"

  # Simulate a stale lock from a dead PID
  printf '999999\n' > "${lock_file}"

  run ./shimmer/bin/shimmer --state-dir="${STATE_DIR}"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "stale lock" ]]
  [ ! -f "${lock_file}" ]
}
