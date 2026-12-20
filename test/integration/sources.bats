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

@test "failed source batches leave the registry and links unchanged" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  mkdir -p "${TEST_DIR}/existing/pkg/bin" "${TEST_DIR}/valid/pkg/bin"
  touch "${TEST_DIR}/existing/pkg/bin/existing" "${TEST_DIR}/valid/pkg/bin/new-tool"
  ./bin/shimmer dir add "${TEST_DIR}/existing"
  registry="${XDG_CONFIG_HOME}/shimmer/sources.list"
  cp "$registry" "${TEST_DIR}/before"

  run ./bin/shimmer dir add "${TEST_DIR}/valid" "${TEST_DIR}/missing"
  [ "$status" -ne 0 ]
  cmp "$registry" "${TEST_DIR}/before"
  [ ! -L "${TARGET_DIR}/bin/new-tool" ]
}

@test "dir rm preflights remaining sources before removing any links" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  mkdir -p "${TEST_DIR}/removed/pkg/bin" "${TEST_DIR}/remaining/pkg/profile.d"
  touch "${TEST_DIR}/removed/pkg/bin/old"
  ./bin/shimmer dir add "${TEST_DIR}/removed" "${TEST_DIR}/remaining"
  registry="${XDG_CONFIG_HOME}/shimmer/sources.list"
  cp "$registry" "${TEST_DIR}/before"
  mkdir -p "${TARGET_DIR}/profile.d"
  touch "${TEST_DIR}/remaining/pkg/profile.d/new.sh"
  printf 'external\n' > "${TARGET_DIR}/profile.d/50--${TEST_DIR##*/}-remaining--pkg--new.sh"

  run ./bin/shimmer dir rm "${TEST_DIR}/removed"
  [ "$status" -ne 0 ]
  cmp "$registry" "${TEST_DIR}/before"
  [ -L "${TARGET_DIR}/bin/old" ]
}

@test "registry distinguishes sibling prefixes and round-trips comma paths" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  mkdir -p "${TEST_DIR}/source-one/pkg/bin" "${TEST_DIR}/source/pkg/bin" "${TEST_DIR}/tools,old/pkg/bin"
  touch "${TEST_DIR}/source-one/pkg/bin/one" "${TEST_DIR}/source/pkg/bin/two" "${TEST_DIR}/tools,old/pkg/bin/three"
  ./bin/shimmer dir add "${TEST_DIR}/source-one" "${TEST_DIR}/source" "${TEST_DIR}/tools,old"
  [ -L "${TARGET_DIR}/bin/one" ]
  [ -L "${TARGET_DIR}/bin/two" ]
  [ -L "${TARGET_DIR}/bin/three" ]
  run ./bin/shimmer dir list
  [ "$status" -eq 0 ]
  [[ "$output" == *"${TEST_DIR}/tools,old (sequence="* ]]

  ./bin/shimmer dir rm "${TEST_DIR}/tools,old" "${TEST_DIR}/source"
  [ ! -L "${TARGET_DIR}/bin/two" ]
  [ ! -L "${TARGET_DIR}/bin/three" ]
  [ -L "${TARGET_DIR}/bin/one" ]
}

@test "a prior manifest from a different target or a legacy pair does not establish ownership" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/first"
  mkdir -p "${TEST_DIR}/registered/pkg/bin" "${TEST_DIR}/second/bin"
  touch "${TEST_DIR}/registered/pkg/bin/old"
  ./bin/shimmer dir add "${TEST_DIR}/registered"
  manifest="${XDG_STATE_HOME}/shimmer/manifest.tsv"
  cp "$manifest" "${TEST_DIR}/bound"
  printf '[sources]\npath=%s\n' "${SANDBOX}" > "${XDG_CONFIG_HOME}/shimmer/sources.list"
  ln -s "${TEST_DIR}/registered/pkg/bin/old" "${TEST_DIR}/second/bin/old"

  ./bin/shimmer apply --target-dir="${TEST_DIR}/second" bin
  [ -L "${TEST_DIR}/second/bin/old" ]

  cp "${TEST_DIR}/bound" "$manifest"
  manifest_to_legacy "$manifest"
  ./bin/shimmer apply bin
  [ -L "${TEST_DIR}/first/bin/old" ]
}

@test "shimmer remove honors all sources.list roots and --source-dir scopes removal" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  src1="${TEST_DIR}/src1"
  src2="${TEST_DIR}/src2"
  mkdir -p "${src1}/p1/bin" "${src2}/p2/bin"
  touch "${src1}/p1/bin/one" "${src2}/p2/bin/two"
  ./bin/shimmer dir add "${src1}" "${src2}"
  echo "keep" > "${TARGET_DIR}/bin/external"
  [ -L "${TARGET_DIR}/bin/one" ]
  [ -L "${TARGET_DIR}/bin/two" ]

  run ./bin/shimmer remove --source-dir="${src1}" bin
  [ "$status" -eq 0 ]
  [ ! -e "${TARGET_DIR}/bin/one" ]
  [ -L "${TARGET_DIR}/bin/two" ]
  [ -f "${TARGET_DIR}/bin/external" ]

  ./bin/shimmer apply bin
  [ -L "${TARGET_DIR}/bin/one" ]

  run ./bin/shimmer remove bin
  [ "$status" -eq 0 ]
  [ ! -e "${TARGET_DIR}/bin/one" ]
  [ ! -e "${TARGET_DIR}/bin/two" ]
  [ -f "${TARGET_DIR}/bin/external" ]
}
