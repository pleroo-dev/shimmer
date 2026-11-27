#!/usr/bin/env bats

load "../../test_helper"

setup() {
  common_setup
  source "${REPO_ROOT}/lib/log.sh"
  source "${REPO_ROOT}/lib/link.sh"
  source "${REPO_ROOT}/lib/refactor.sh"
}

teardown() {
  common_teardown
}

@test "refactor__parse_items handles single file" {
  local ext_dir="${TEST_DIR}/external"
  mkdir -p "${ext_dir}"
  touch "${ext_dir}/tool.sh"
  chmod +x "${ext_dir}/tool.sh"

  run refactor__parse_items "${ext_dir}/tool.sh"
  [ "${status}" -eq 0 ]
  local real_tool
  real_tool="$(cd "${ext_dir}" && pwd -P)/tool.sh"
  [ "${output}" = "${real_tool}	tool.sh" ]
}

@test "refactor__parse_items handles inline renaming with colon" {
  local ext_dir="${TEST_DIR}/external"
  mkdir -p "${ext_dir}"
  touch "${ext_dir}/deploy-helper.sh"

  run refactor__parse_items "${ext_dir}/deploy-helper.sh:deploy"
  [ "${status}" -eq 0 ]
  local real_tool
  real_tool="$(cd "${ext_dir}" && pwd -P)/deploy-helper.sh"
  [ "${output}" = "${real_tool}	deploy" ]
}

@test "refactor__parse_items handles comma-separated files" {
  local ext_dir="${TEST_DIR}/external"
  mkdir -p "${ext_dir}"
  touch "${ext_dir}/t1" "${ext_dir}/t2"

  run refactor__parse_items "${ext_dir}/t1,${ext_dir}/t2:custom-t2"
  [ "${status}" -eq 0 ]
  local real_t1 real_t2
  real_t1="$(cd "${ext_dir}" && pwd -P)/t1"
  real_t2="$(cd "${ext_dir}" && pwd -P)/t2"

  local expected
  expected="$(printf '%s\tt1\n%s\tcustom-t2' "${real_t1}" "${real_t2}")"
  [ "${output}" = "${expected}" ]
}

@test "refactor__parse_items expands directory regular files" {
  local ext_dir="${TEST_DIR}/external/utils"
  mkdir -p "${ext_dir}"
  touch "${ext_dir}/cmdA" "${ext_dir}/cmdB"
  mkdir -p "${ext_dir}/nested_dir"
  touch "${ext_dir}/nested_dir/ignored"

  run refactor__parse_items "${ext_dir}"
  [ "${status}" -eq 0 ]
  local real_a real_b
  real_a="$(cd "${ext_dir}" && pwd -P)/cmdA"
  real_b="$(cd "${ext_dir}" && pwd -P)/cmdB"

  [[ "${output}" =~ "${real_a}	cmdA" ]]
  [[ "${output}" =~ "${real_b}	cmdB" ]]
  # nested directory itself should not be emitted
  [[ ! "${output}" =~ "nested_dir" ]]
}

@test "refactor__create_overlay generates relative symlinks under XDG_CONFIG_HOME" {
  local ext_dir="${TEST_DIR}/ext"
  mkdir -p "${ext_dir}"
  touch "${ext_dir}/mybin.sh"
  chmod +x "${ext_dir}/mybin.sh"
  touch "${ext_dir}/env.sh"

  local config_dir="${TEST_DIR}/config"
  export XDG_CONFIG_HOME="${config_dir}"

  run refactor__create_overlay "my-tools" "${ext_dir}/mybin.sh:mybin" "${ext_dir}/env.sh"
  [ "${status}" -eq 0 ]
  [ "${output}" = "${config_dir}/shimmer/refactor/my-tools" ]

  local bin_link="${config_dir}/shimmer/refactor/my-tools/bin/mybin"
  [ -L "${bin_link}" ]
  local target
  target="$(readlink "${bin_link}")"
  # Target must be relative
  [[ "${target}" =~ ^\.\./ ]]
  # Target resolves to original file
  [ -f "${bin_link}" ]

  local profile_link="${config_dir}/shimmer/refactor/my-tools/profile.d/env.sh"
  [ -L "${profile_link}" ]
  local ptarget
  ptarget="$(readlink "${profile_link}")"
  [[ "${ptarget}" =~ ^\.\./ ]]
  [ -f "${profile_link}" ]
}

@test "refactor__create_overlay warns when bin item is not executable" {
  local ext_dir="${TEST_DIR}/ext"
  mkdir -p "${ext_dir}"
  touch "${ext_dir}/not_exec.sh"
  chmod -x "${ext_dir}/not_exec.sh"

  local config_dir="${TEST_DIR}/config"
  export XDG_CONFIG_HOME="${config_dir}"

  run refactor__create_overlay "my-tools" "${ext_dir}/not_exec.sh" ""
  [ "${status}" -eq 0 ]
  [[ "${output}" =~ "not executable" ]]
}

@test "refactor__parse_items preserves whitespace in paths" {
  local ext_dir="${TEST_DIR}/ext tools"
  mkdir -p "${ext_dir}"
  touch "${ext_dir}/tool one.sh" "${ext_dir}/tool two.sh"
  chmod +x "${ext_dir}/tool one.sh" "${ext_dir}/tool two.sh"

  run refactor__parse_items "${ext_dir}/tool one.sh,${ext_dir}/tool two.sh:tool2"
  [ "${status}" -eq 0 ]

  local real_1 real_2
  real_1="$(cd "${ext_dir}" && pwd -P)/tool one.sh"
  real_2="$(cd "${ext_dir}" && pwd -P)/tool two.sh"

  local expected
  expected="$(printf '%s\ttool one.sh\n%s\ttool2' "${real_1}" "${real_2}")"
  [ "${output}" = "${expected}" ]
}

@test "refactor__create_overlay prunes stale symlinks on update" {
  local ext_dir="${TEST_DIR}/ext"
  mkdir -p "${ext_dir}"
  touch "${ext_dir}/t1.sh" "${ext_dir}/t2.sh"
  chmod +x "${ext_dir}/t1.sh" "${ext_dir}/t2.sh"

  local config_dir="${TEST_DIR}/config"
  export XDG_CONFIG_HOME="${config_dir}"

  # First run links t1.sh and t2.sh
  run refactor__create_overlay "my-tools" "${ext_dir}/t1.sh,${ext_dir}/t2.sh" ""
  [ "${status}" -eq 0 ]
  [ -L "${config_dir}/shimmer/refactor/my-tools/bin/t1.sh" ]
  [ -L "${config_dir}/shimmer/refactor/my-tools/bin/t2.sh" ]

  # Second run removes t1.sh and only links t2.sh
  run refactor__create_overlay "my-tools" "${ext_dir}/t2.sh" ""
  [ "${status}" -eq 0 ]
  [ ! -L "${config_dir}/shimmer/refactor/my-tools/bin/t1.sh" ]
  [ -L "${config_dir}/shimmer/refactor/my-tools/bin/t2.sh" ]
}
