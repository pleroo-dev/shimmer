#!/usr/bin/env bats

load ../test_helper

setup() {
  common_setup
}

teardown() {
  common_teardown
}

@test "shimmer dir add persists canonical path and applies symlinks" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  extra_src="${TEST_DIR}/extra_pkgs"
  mkdir -p "${extra_src}/tool1/bin" "${extra_src}/tool1/profile.d"
  touch "${extra_src}/tool1/bin/tool1-bin"
  touch "${extra_src}/tool1/profile.d/tool1.sh"

  run ./bin/shimmer dir add "${extra_src}"
  [ "$status" -eq 0 ]

  # Check sources.list contains extra_pkgs
  sources_file="${XDG_CONFIG_HOME}/shimmer/sources.list"
  [ -f "${sources_file}" ]
  grep -q "${extra_src}" "${sources_file}"

  # Verify link was applied
  expected_pfx="${TEST_DIR##*/}-extra_pkgs"
  [ -L "${TEST_DIR}/target/bin/tool1-bin" ]
  [ -L "${TEST_DIR}/target/profile.d/50--${expected_pfx}--tool1--tool1.sh" ]
}

@test "shimmer dir add and rm preserve paths with spaces" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  space_src="${TEST_DIR}/my space pkgs"
  mkdir -p "${space_src}/spacetool/bin"
  touch "${space_src}/spacetool/bin/spacecmd"

  run ./bin/shimmer dir add "${space_src}"
  [ "$status" -eq 0 ]

  sources_file="${XDG_CONFIG_HOME}/shimmer/sources.list"
  [ -f "${sources_file}" ]
  grep -Fq "${space_src}" "${sources_file}"
  [ -L "${TEST_DIR}/target/bin/spacecmd" ]

  run ./bin/shimmer dir rm "${space_src}"
  [ "$status" -eq 0 ]
  ! grep -Fq "${space_src}" "${sources_file}"
  [ ! -L "${TEST_DIR}/target/bin/spacecmd" ]
}

@test "shimmer dir add supports explicit sequence and prefix attributes" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  work_src="${TEST_DIR}/work_pkgs"
  mkdir -p "${work_src}/worktool/bin" "${work_src}/worktool/profile.d"
  touch "${work_src}/worktool/bin/mycmd" "${work_src}/worktool/profile.d/env.sh"

  # Pre-create legacy unsequenced symlink to verify upgrade pruning
  mkdir -p "${TEST_DIR}/target/profile.d"
  ln -s "../../work_pkgs/worktool/profile.d/env.sh" "${TEST_DIR}/target/profile.d/worktool--env.sh"

  run ./bin/shimmer dir add "${work_src}" sequence=10 prefix=corp
  [ "$status" -eq 0 ]

  # Verify prefixed symlinks and pruned legacy symlink
  [ -L "${TEST_DIR}/target/bin/corp--worktool--mycmd" ]
  [ -L "${TEST_DIR}/target/profile.d/10--corp--worktool--env.sh" ]
  [ ! -L "${TEST_DIR}/target/profile.d/worktool--env.sh" ]
}

@test "shimmer dir rm removes entry and prunes orphaned links" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  extra_src="${TEST_DIR}/extra_pkgs"
  mkdir -p "${extra_src}/tool1/bin"
  touch "${extra_src}/tool1/bin/tool1-bin"

  ./bin/shimmer dir add "${extra_src}"
  [ -L "${TEST_DIR}/target/bin/tool1-bin" ]

  run ./bin/shimmer dir rm "${extra_src}"
  [ "$status" -eq 0 ]

  # Verify entry removed and link pruned
  sources_file="${XDG_CONFIG_HOME}/shimmer/sources.list"
  ! grep -q "${extra_src}" "${sources_file}" || false
  [ ! -e "${TEST_DIR}/target/bin/tool1-bin" ]
}

@test "shimmer list shows configured sources with attributes" {
  cd "${SANDBOX}"

  src_a="${TEST_DIR}/src_a"
  mkdir -p "${src_a}/pkg_a/bin"
  touch "${src_a}/pkg_a/bin/bin_a"

  ./bin/shimmer dir add "${src_a}" sequence=20 prefix=team

  run ./bin/shimmer list
  [ "$status" -eq 0 ]
  [[ "$output" =~ "${src_a} (sequence=20, prefix=team, packages=pkg_a)" ]]
}

@test "shimmer apply continues cleanly when a configured source is unmounted or missing" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  valid_src="${TEST_DIR}/valid_src"
  mkdir -p "${valid_src}/goodpkg/bin"
  touch "${valid_src}/goodpkg/bin/goodtool"

  missing_src="${TEST_DIR}/missing_dir_does_not_exist"

  ./bin/shimmer dir add "${valid_src}"
  # Manually append missing directory to sources.list
  sources_file="${XDG_CONFIG_HOME}/shimmer/sources.list"
  printf 'path=%s\n' "${missing_src}" >> "${sources_file}"

  run --separate-stderr ./bin/shimmer apply
  [ "$status" -eq 0 ]
  [[ "$stderr" =~ "does not exist: ${missing_src}" || "$stderr" =~ "does not exist or is unmounted: ${missing_src}" ]]
  [ -L "${TEST_DIR}/target/bin/goodtool" ]
}

@test "shimmer apply prunes links when source is removed directly from sources.list" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"

  src1="${TEST_DIR}/src1"
  mkdir -p "${src1}/pkg1/bin"
  touch "${src1}/pkg1/bin/tool1"
  chmod +x "${src1}/pkg1/bin/tool1"

  src2="${TEST_DIR}/src2"
  mkdir -p "${src2}/pkg2/bin"
  touch "${src2}/pkg2/bin/tool2"
  chmod +x "${src2}/pkg2/bin/tool2"

  ./bin/shimmer dir add "${src1}"
  ./bin/shimmer dir add "${src2}"
  [ -L "${TARGET_DIR}/bin/tool1" ]
  [ -L "${TARGET_DIR}/bin/tool2" ]

  # Manually edit sources.list to remove src1 (simulating user edit)
  sources_file="${XDG_CONFIG_HOME}/shimmer/sources.list"
  grep -v "${src1}" "${sources_file}" > "${sources_file}.tmp" && mv "${sources_file}.tmp" "${sources_file}"

  run ./bin/shimmer apply
  [ "$status" -eq 0 ]

  # tool1 must be pruned because src1 is no longer in sources.list
  [ ! -L "${TARGET_DIR}/bin/tool1" ]
  [ -L "${TARGET_DIR}/bin/tool2" ]
}
