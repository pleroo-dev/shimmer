#!/usr/bin/env bats

load ../test_helper

@test "an explicitly empty overlay category prunes only its managed links" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  mkdir "${TEST_DIR}/commands" "${TEST_DIR}/empty"
  printf '#!/bin/sh\n' > "${TEST_DIR}/commands/overlay-tool"
  chmod +x "${TEST_DIR}/commands/overlay-tool"
  printf ':\n' > "${TEST_DIR}/overlay-profile.sh"
  ./bin/shimmer refactor --as=demo --bin="${TEST_DIR}/commands" --profile="${TEST_DIR}/overlay-profile.sh"
  [ -L "${TARGET_DIR}/bin/overlay-tool" ]
  [ -L "${TARGET_DIR}/profile.d/50--demo--overlay-profile.sh" ]
  ln -s "${TEST_DIR}/missing" "${TARGET_DIR}/bin/unrelated"

  run ./bin/shimmer refactor --as=demo --bin="${TEST_DIR}/empty"
  [ "$status" -eq 0 ]
  [ ! -L "${TARGET_DIR}/bin/overlay-tool" ]
  [ -L "${TARGET_DIR}/profile.d/50--demo--overlay-profile.sh" ]
  [ -L "${TARGET_DIR}/bin/unrelated" ]
}

@test "refactor leaves the existing overlay intact when link preflight fails" {
  cd "${SANDBOX}"
  export TARGET_DIR="${TEST_DIR}/target"
  printf 'echo first\n' > "${TEST_DIR}/first.sh"
  printf 'echo second\n' > "${TEST_DIR}/second.sh"
  ./bin/shimmer refactor --as=demo --profile="${TEST_DIR}/first.sh"
  printf 'external\n' > "${TARGET_DIR}/profile.d/50--demo--second.sh"

  run ./bin/shimmer refactor --as=demo --profile="${TEST_DIR}/second.sh"
  [ "$status" -ne 0 ]
  [ "$(realpath "${TARGET_DIR}/profile.d/50--demo--first.sh")" = "${TEST_DIR}/first.sh" ]
  [ "$(cat "${TARGET_DIR}/profile.d/50--demo--second.sh")" = external ]
}

setup() {
  common_setup
  export SHIMMER_BIN="${REPO_ROOT}/bin/shimmer"
  export TARGET_DIR="${TEST_DIR}/target"
  export STATE_DIR="${TEST_DIR}/state"
  export CONFIG_DIR="${TEST_DIR}/config"
  export XDG_STATE_HOME="${STATE_DIR}"
  export XDG_CONFIG_HOME="${CONFIG_DIR}"
  mkdir -p "${TARGET_DIR}/bin" "${TARGET_DIR}/profile.d" "${STATE_DIR}" "${CONFIG_DIR}/shimmer"
}

teardown() {
  common_teardown
}

@test "refactor creates overlay, registers into sources.list, and links into target" {
  local ext_repo="${TEST_DIR}/iterm-utils"
  mkdir -p "${ext_repo}"
  cat <<'EOF' >"${ext_repo}/imgcat"
#!/usr/bin/env sh
echo "imgcat"
EOF
  chmod +x "${ext_repo}/imgcat"

  cat <<'EOF' >"${ext_repo}/iterm2.sh"
# iterm shell integration
export ITERM=1
EOF

  run "${SHIMMER_BIN}" refactor --as=iterm-utils --bin="${ext_repo}/imgcat" --profile="${ext_repo}/iterm2.sh" --target-dir="${TARGET_DIR}"
  [ "$status" -eq 0 ]

  # 1. Check overlay directory was created with relative symlinks
  local overlay_bin="${CONFIG_DIR}/shimmer/refactor/iterm-utils/bin/imgcat"
  [ -L "${overlay_bin}" ]
  local rel_target
  rel_target="$(readlink "${overlay_bin}")"
  [[ "${rel_target}" =~ ^\.\./ ]]
  [ -f "${overlay_bin}" ]

  local overlay_profile="${CONFIG_DIR}/shimmer/refactor/iterm-utils/profile.d/iterm2.sh"
  [ -L "${overlay_profile}" ]
  [ -f "${overlay_profile}" ]

  # 2. Check sources.list contains the refactor entry with as=iterm-utils
  local sources_list="${CONFIG_DIR}/shimmer/sources.list"
  [ -f "${sources_list}" ]
  run cat "${sources_list}"
  [[ "${output}" =~ "path=${CONFIG_DIR}/shimmer/refactor/iterm-utils" ]]
  [[ "${output}" =~ "as=iterm-utils" ]]

  # 3. Check target directory contains root-overlay basename links
  local target_bin="${TARGET_DIR}/bin/imgcat"
  [ -L "${target_bin}" ]
  [ -f "${target_bin}" ]
  [ "$("${target_bin}")" = "imgcat" ]

  local target_profile="${TARGET_DIR}/profile.d/50--iterm-utils--iterm2.sh"
  [ -L "${target_profile}" ]
  [ -f "${target_profile}" ]
  grep -Fq "profile.d/50--iterm-utils--iterm2.sh" "${STATE_DIR}/shimmer/manifest.tsv"
}

@test "refactor supports direct directory expansion and inline command renaming" {
  local ext_repo="${TEST_DIR}/ext-tools"
  mkdir -p "${ext_repo}/binaries"
  cat <<'EOF' >"${ext_repo}/binaries/helper1.sh"
#!/usr/bin/env sh
echo "h1"
EOF
  chmod +x "${ext_repo}/binaries/helper1.sh"

  cat <<'EOF' >"${ext_repo}/deploy-tool.sh"
#!/usr/bin/env sh
echo "deploying"
EOF
  chmod +x "${ext_repo}/deploy-tool.sh"

  run "${SHIMMER_BIN}" refactor --as=mytools --bin="${ext_repo}/binaries,${ext_repo}/deploy-tool.sh:deploy" --target-dir="${TARGET_DIR}"
  [ "$status" -eq 0 ]

  # Verify helper1 was expanded
  [ -L "${CONFIG_DIR}/shimmer/refactor/mytools/bin/helper1.sh" ]
  [ -L "${TARGET_DIR}/bin/helper1.sh" ]

  # Verify deploy-tool.sh was renamed to deploy
  [ -L "${CONFIG_DIR}/shimmer/refactor/mytools/bin/deploy" ]
  [ -L "${TARGET_DIR}/bin/deploy" ]
  [ "$("${TARGET_DIR}/bin/deploy")" = "deploying" ]
}

@test "refactor preserves paths containing spaces and prunes stale overlay symlinks on update" {
  local ext_repo="${TEST_DIR}/ext tools with spaces"
  mkdir -p "${ext_repo}"
  cat <<'EOF' >"${ext_repo}/space cmd.sh"
#!/usr/bin/env sh
echo "space-ok"
EOF
  chmod +x "${ext_repo}/space cmd.sh"

  cat <<'EOF' >"${ext_repo}/extra cmd.sh"
#!/usr/bin/env sh
echo "extra"
EOF
  chmod +x "${ext_repo}/extra cmd.sh"

  # Initial refactor with two commands containing spaces
  run "${SHIMMER_BIN}" refactor --as=space-pkg --bin="${ext_repo}/space cmd.sh,${ext_repo}/extra cmd.sh:extra" --target-dir="${TARGET_DIR}"
  [ "$status" -eq 0 ]

  local overlay_space="${CONFIG_DIR}/shimmer/refactor/space-pkg/bin/space cmd.sh"
  local overlay_extra="${CONFIG_DIR}/shimmer/refactor/space-pkg/bin/extra"
  [ -L "${overlay_space}" ]
  [ -L "${overlay_extra}" ]
  [ -L "${TARGET_DIR}/bin/space cmd.sh" ]
  [ -L "${TARGET_DIR}/bin/extra" ]

  # Update refactor omitting extra cmd.sh
  run "${SHIMMER_BIN}" refactor --as=space-pkg --bin="${ext_repo}/space cmd.sh" --target-dir="${TARGET_DIR}"
  [ "$status" -eq 0 ]

  # overlay_extra must be pruned from overlay dir and target dir
  [ -L "${overlay_space}" ]
  [ ! -L "${overlay_extra}" ]
  [ -L "${TARGET_DIR}/bin/space cmd.sh" ]
  [ ! -L "${TARGET_DIR}/bin/extra" ]
}
