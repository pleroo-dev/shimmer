#!/usr/bin/env bats

load ../../test_helper

setup() {
  common_setup
  source "${REPO_ROOT}/lib/log.sh"
  source "${REPO_ROOT}/lib/source.sh"
}

teardown() {
  common_teardown
}

@test "source__file_path resolves config directory and state fallback" {
  config_sources="${HOME}/.config/shimmer/sources.list"
  state_sources="${TEST_DIR}/home/.local/state/shimmer/sources.list"

  # Neither exists yet -> defaults to config_sources
  run source__file_path "${TEST_DIR}/home/.local/state"
  [ "$status" -eq 0 ]
  [ "$output" = "${config_sources}" ]

  # State exists, config does not -> state_sources
  mkdir -p "${TEST_DIR}/home/.local/state/shimmer"
  touch "${state_sources}"
  run source__file_path "${TEST_DIR}/home/.local/state"
  [ "$status" -eq 0 ]
  [ "$output" = "${state_sources}" ]

  # Config exists -> config_sources takes priority
  mkdir -p "${HOME}/.config/shimmer"
  touch "${config_sources}"
  run source__file_path "${TEST_DIR}/home/.local/state"
  [ "$status" -eq 0 ]
  [ "$output" = "${config_sources}" ]
}

@test "source__read parses declarative sources.list with comments, blank lines, and sequence" {
  sources_file="${TEST_DIR}/sources.list"
  pkg1="${TEST_DIR}/pkg1"
  pkg2="${TEST_DIR}/pkg2"
  mkdir -p "${pkg1}" "${pkg2}"

  cat <<EOF >"${sources_file}"
# This is a comment
[sources]

path=${pkg1} sequence=10 prefix=first
path=${pkg2} sequence=90 as=second
EOF

  source__read "${sources_file}"
  [ -n "${SOURCE__ACTIVE_SOURCES}" ]

  expected_first="$(realpath "${pkg1}")"
  expected_second="$(realpath "${pkg2}")"
  [[ "${SOURCE__ACTIVE_SOURCES}" =~ "${expected_first}"[[:space:]]+"10"[[:space:]]+"first" ]]
  [[ "${SOURCE__ACTIVE_SOURCES}" =~ "${expected_second}"[[:space:]]+"90"[[:space:]]+"second" ]]
}

@test "source__read handles tilde expansion" {
  sources_file="${TEST_DIR}/sources.list"
  tilde_dir="${HOME}/tools"
  mkdir -p "${tilde_dir}"

  cat <<EOF >"${sources_file}"
[sources]
~/tools sequence=20
EOF

  source__read "${sources_file}"
  expected_dir="$(realpath "${tilde_dir}")"
  [[ "${SOURCE__ACTIVE_SOURCES}" =~ "${expected_dir}"[[:space:]]+"20" ]]
}

@test "source__read emits warning for unmounted or missing source directory" {
  sources_file="${TEST_DIR}/sources.list"
  valid_dir="${TEST_DIR}/valid"
  missing_dir="${TEST_DIR}/missing_dir"
  mkdir -p "${valid_dir}"

  cat <<EOF >"${sources_file}"
[sources]
path=${valid_dir}
path=${missing_dir}
EOF

  run --separate-stderr bash -c "
    source '${REPO_ROOT}/lib/log.sh'
    source '${REPO_ROOT}/lib/source.sh'
    source__read '${sources_file}'
  "
  [ "$status" -eq 0 ]
  [[ "$stderr" =~ "Warning: Configured source directory does not exist: ${missing_dir}" ]]
}

@test "source__add canonicalizes path and is idempotent" {
  sources_file="${TEST_DIR}/sources.list"
  target_dir="${TEST_DIR}/my_pkgs"
  mkdir -p "${target_dir}"

  run source__add "${sources_file}" "${target_dir}" sequence=30 prefix=work
  [ "$status" -eq 0 ]

  # Verify entry added
  run grep "path=$(realpath "${target_dir}")" "${sources_file}"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "sequence=30" ]]
  [[ "$output" =~ "prefix=work" ]]

  # Adding again does not duplicate
  run source__add "${sources_file}" "${target_dir}"
  [ "$status" -eq 0 ]
  count="$(grep -c "path=$(realpath "${target_dir}")" "${sources_file}")"
  [ "$count" -eq 1 ]
}

@test "source__add errors on non-existent directory" {
  sources_file="${TEST_DIR}/sources.list"
  run --separate-stderr bash -c "
    source '${REPO_ROOT}/lib/log.sh'
    source '${REPO_ROOT}/lib/source.sh'
    source__add '${sources_file}' '${TEST_DIR}/nonexistent'
  "
  [ "$status" -ne 0 ]
  [[ "$stderr" =~ "Source directory does not exist" ]]
}

@test "source__remove removes specified source from sources.list" {
  sources_file="${TEST_DIR}/sources.list"
  dir_a="${TEST_DIR}/dir_a"
  dir_b="${TEST_DIR}/dir_b"
  mkdir -p "${dir_a}" "${dir_b}"

  source__add "${sources_file}" "${dir_a}" sequence=10
  source__add "${sources_file}" "${dir_b}" sequence=20

  run source__remove "${sources_file}" "${dir_a}"
  [ "$status" -eq 0 ]

  run grep "path=$(realpath "${dir_a}")" "${sources_file}"
  [ "$status" -ne 0 ]

  run grep "path=$(realpath "${dir_b}")" "${sources_file}"
  [ "$status" -eq 0 ]
}

@test "source__list prints configured sources with metadata" {
  sources_file="${TEST_DIR}/sources.list"
  dir_a="${TEST_DIR}/dir_a"
  mkdir -p "${dir_a}"

  source__add "${sources_file}" "${dir_a}" sequence=15 prefix=custom

  run source__list "${sources_file}"
  [ "$status" -eq 0 ]
  [[ "$output" =~ "$(realpath "${dir_a}") (sequence=15, prefix=custom)" ]]
}

@test "source__add upgrades legacy flat file to [sources] section" {
  sources_file="${TEST_DIR}/sources.list"
  dir_a="${TEST_DIR}/dir_a"
  dir_b="${TEST_DIR}/dir_b"
  mkdir -p "${dir_a}" "${dir_b}"

  # Create legacy flat file
  printf '%s\n' "${dir_a}" > "${sources_file}"

  run source__add "${sources_file}" "${dir_b}" sequence=20
  [ "$status" -eq 0 ]

  # File must now contain [sources] header and both paths as declarative lines
  run grep "^\[sources\]" "${sources_file}"
  [ "$status" -eq 0 ]

  run grep "path=$(realpath "${dir_a}")" "${sources_file}"
  [ "$status" -eq 0 ]

  run grep "path=$(realpath "${dir_b}")" "${sources_file}"
  [ "$status" -eq 0 ]

  # Reading the file should not produce any missing directory warnings
  run --separate-stderr bash -c "
    source '${REPO_ROOT}/lib/log.sh'
    source '${REPO_ROOT}/lib/source.sh'
    source__read '${sources_file}'
  "
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
}

@test "source__remove removes sources configured with tilde prefix" {
  sources_file="${TEST_DIR}/sources.list"
  tilde_dir="${HOME}/my_tools"
  mkdir -p "${tilde_dir}"

  cat <<EOF >"${sources_file}"
[sources]
path=~/my_tools sequence=10
EOF

  # Remove using expanded path
  run source__remove "${sources_file}" "$(realpath "${tilde_dir}")"
  [ "$status" -eq 0 ]

  run grep "my_tools" "${sources_file}"
  [ "$status" -ne 0 ]
}

@test "source__default_prefix derives parent-basename and falls back at root" {
  run source__default_prefix "/Users/mark/work-tools"
  [ "$status" -eq 0 ]
  [ "$output" = "mark-work-tools" ]

  run source__default_prefix "/opt"
  [ "$status" -eq 0 ]
  [ "$output" = "opt" ]
}

@test "source__read defaults omitted prefix to parent-basename across declarative, legacy, and root-child paths" {
  sources_file="${TEST_DIR}/sources.list"
  work_dir="${TEST_DIR}/work-tools"
  custom_dir="${TEST_DIR}/custom-tools"
  mkdir -p "${work_dir}" "${custom_dir}"

  canon_work="$(realpath "${work_dir}")"
  parent_base="${canon_work%/*}"
  parent_base="${parent_base##*/}"
  expected_default_pfx="${parent_base}-work-tools"

  cat <<EOF >"${sources_file}"
[sources]
path=${work_dir}
path=${custom_dir} as=my-custom
path=/usr
EOF

  source__read "${sources_file}"
  [[ "${SOURCE__ACTIVE_SOURCES}" == *"${canon_work}	50	${expected_default_pfx}	0"* ]]
  [[ "${SOURCE__ACTIVE_SOURCES}" == *"$(realpath "${custom_dir}")	50	my-custom	1"* ]]
  [[ "${SOURCE__ACTIVE_SOURCES}" == *"/usr	50	usr	0"* ]]

  # Legacy flat file also uses parent-basename with custom flag 0
  flat_file="${TEST_DIR}/flat_sources.list"
  printf '%s\n' "${work_dir}" >"${flat_file}"
  source__read "${flat_file}"
  [[ "${SOURCE__ACTIVE_SOURCES}" == *"${canon_work}	50	${expected_default_pfx}	0"* ]]
}
