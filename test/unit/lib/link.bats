#!/usr/bin/env bats

load ../../test_helper

setup() {
  common_setup
  source "${REPO_ROOT}/lib/log.sh"
  source "${REPO_ROOT}/lib/link.sh"
}

teardown() {
  common_teardown
}

@test "link__make_relative calculates relative paths accurately" {
  run link__make_relative "/a/b/target/bin" "/a/b/source/pkg/bin/tool"
  [ "$status" -eq 0 ]
  [ "$output" = "../../source/pkg/bin/tool" ]

  run link__make_relative "/home/user/.local/bin" "/home/user/.local/bin/nested/tool"
  [ "$status" -eq 0 ]
  [ "$output" = "nested/tool" ]
}

@test "link__apply links unique binaries and namespaced profile scripts" {
  run link__apply "${SANDBOX}" "${TEST_DIR}/target" "bin profile.d"
  [ "$status" -eq 0 ]

  expected_pfx="${TEST_DIR##*/}-sandbox"
  # Unique binary foo-thang should link as bare name under default prefix
  [ -L "${TEST_DIR}/target/bin/foo-thang" ]
  # profile.d files link as {padded_seq}--{prefix}--{pkg}--{basename}
  [ -L "${TEST_DIR}/target/profile.d/50--${expected_pfx}--foo--some.lib" ]
  [ -L "${TEST_DIR}/target/profile.d/50--${expected_pfx}--bar--some.lib" ]
  [ -L "${TEST_DIR}/target/profile.d/50--${expected_pfx}--zee--some.lib" ]
}

@test "link__apply falls back to namespaced links on binary collision" {
  run --separate-stderr link__apply "${SANDBOX}" "${TEST_DIR}/target" "bin"
  [ "$status" -eq 0 ]

  # bar-thang exists in both bar and zee -> should fall back to bar--bar-thang and zee--bar-thang
  [ ! -e "${TEST_DIR}/target/bin/bar-thang" ]
  [ -L "${TEST_DIR}/target/bin/bar--bar-thang" ]
  [ -L "${TEST_DIR}/target/bin/zee--bar-thang" ]
  # Collision warning emitted to stderr
  [[ "$stderr" =~ "Found multiple bin/bar-thang sources" ]]
}

@test "link__apply preserves external files and links incoming with prefix" {
  mkdir -p "${TEST_DIR}/target/bin"
  echo "external binary" > "${TEST_DIR}/target/bin/foo-thang"

  run --separate-stderr link__apply "${SANDBOX}" "${TEST_DIR}/target" "bin"
  [ "$status" -eq 0 ]

  # External file preserved
  [ -f "${TEST_DIR}/target/bin/foo-thang" ]
  [ "$(cat "${TEST_DIR}/target/bin/foo-thang")" = "external binary" ]
  # Incoming package file linked with prefix
  [ -L "${TEST_DIR}/target/bin/foo--foo-thang" ]
  # External collision warning emitted to stderr
  [[ "$stderr" =~ "Found multiple bin/foo-thang sources beneath" ]]
}

@test "link__remove prunes owned links and preserves external files" {
  link__apply "${SANDBOX}" "${TEST_DIR}/target" "bin profile.d"
  echo "external binary" > "${TEST_DIR}/target/bin/unmanaged"

  run link__remove "${SANDBOX}" "${TEST_DIR}/target" "bin profile.d"
  [ "$status" -eq 0 ]

  expected_pfx="${TEST_DIR##*/}-sandbox"
  # Owned links removed
  [ ! -e "${TEST_DIR}/target/bin/foo-thang" ]
  [ ! -e "${TEST_DIR}/target/profile.d/50--${expected_pfx}--foo--some.lib" ]
  # External unmanaged file preserved
  [ -f "${TEST_DIR}/target/bin/unmanaged" ]
}

@test "link__remove honors sources.list by default and scopes when explicit=1" {
  source "${REPO_ROOT}/lib/source.sh"
  mkdir -p "${XDG_CONFIG_HOME}/shimmer"
  src1="${TEST_DIR}/src1"
  src2="${TEST_DIR}/src2"
  mkdir -p "${src1}/pkg1/bin" "${src2}/pkg2/bin"
  touch "${src1}/pkg1/bin/tool1" "${src2}/pkg2/bin/tool2"
  printf '[sources]\npath=%s\npath=%s\n' "${src1}" "${src2}" > "${XDG_CONFIG_HOME}/shimmer/sources.list"

  link__apply "" "${TEST_DIR}/target" "bin"
  echo "external" > "${TEST_DIR}/target/bin/keepme"
  [ -L "${TEST_DIR}/target/bin/tool1" ]
  [ -L "${TEST_DIR}/target/bin/tool2" ]

  run link__remove "${src1}" "${TEST_DIR}/target" "bin" 1
  [ "$status" -eq 0 ]
  [ ! -e "${TEST_DIR}/target/bin/tool1" ]
  [ -L "${TEST_DIR}/target/bin/tool2" ]
  [ -f "${TEST_DIR}/target/bin/keepme" ]

  link__apply "" "${TEST_DIR}/target" "bin"
  [ -L "${TEST_DIR}/target/bin/tool1" ]
  run link__remove "${TEST_DIR}/unrelated" "${TEST_DIR}/target" "bin" 0
  [ "$status" -eq 0 ]
  [ ! -e "${TEST_DIR}/target/bin/tool1" ]
  [ ! -e "${TEST_DIR}/target/bin/tool2" ]
  [ -f "${TEST_DIR}/target/bin/keepme" ]
}

@test "link__list does not glob-expand wildcard category operands" {
  mkdir -p "${TEST_DIR}/cwd" "${TEST_DIR}/src/pkg/bin"
  touch "${TEST_DIR}/cwd/bin" "${TEST_DIR}/src/pkg/bin/cmd"
  cd "${TEST_DIR}/cwd"

  run link__list "${TEST_DIR}/src" '*'
  [ "$status" -eq 0 ]
  [[ "$output" != *"packages=pkg"* ]]
}

@test "link__list emits configured sources with inline package directory names" {
  run link__list "${SANDBOX}" "bin profile.d"
  [ "$status" -eq 0 ]
  expected_pfx="${TEST_DIR##*/}-sandbox"
  [[ "$output" == *"${SANDBOX} (sequence=50, prefix=${expected_pfx}, packages="* ]]
  [[ "$output" =~ "bar" ]]
  [[ "$output" =~ "foo" ]]
  [[ "$output" =~ "zee" ]]
  [[ ! "$output" =~ "_ignore_dir" ]]
  [[ ! "$output" =~ ".hidden_pkg" ]]
}

@test "link__apply formats 2-digit and 3-digit padded sequences and prunes widened links" {
  source "${REPO_ROOT}/lib/source.sh"
  sources_file="${XDG_CONFIG_HOME}/shimmer/sources.list"
  mkdir -p "${XDG_CONFIG_HOME}/shimmer"

  src_early="${TEST_DIR}/src_early"
  src_mid="${TEST_DIR}/src_mid"
  src_late="${TEST_DIR}/src_late"
  mkdir -p "${src_early}/pkgA/profile.d" "${src_mid}/pkgB/profile.d" "${src_late}/pkgC/profile.d"
  touch "${src_early}/pkgA/profile.d/env.sh" "${src_mid}/pkgB/profile.d/env.sh" "${src_late}/pkgC/profile.d/env.sh"

  cat <<EOF >"${sources_file}"
[sources]
path=${src_early} sequence=5 prefix=early
path=${src_mid} sequence=50
EOF

  mid_pfx="${TEST_DIR##*/}-src_mid"
  run link__apply "" "${TEST_DIR}/target" "profile.d"
  [ "$status" -eq 0 ]
  [ -L "${TEST_DIR}/target/profile.d/05--early--pkgA--env.sh" ]
  [ -L "${TEST_DIR}/target/profile.d/50--${mid_pfx}--pkgB--env.sh" ]

  # Add sequence=120 -> widens padding to 3 digits and prunes 2-digit links
  printf 'path=%s sequence=120 as=late\n' "${src_late}" >>"${sources_file}"
  run link__apply "" "${TEST_DIR}/target" "profile.d"
  [ "$status" -eq 0 ]
  [ -L "${TEST_DIR}/target/profile.d/005--early--pkgA--env.sh" ]
  [ -L "${TEST_DIR}/target/profile.d/050--${mid_pfx}--pkgB--env.sh" ]
  [ -L "${TEST_DIR}/target/profile.d/120--late--pkgC--env.sh" ]
  [ ! -L "${TEST_DIR}/target/profile.d/05--early--pkgA--env.sh" ]
  [ ! -L "${TEST_DIR}/target/profile.d/50--${mid_pfx}--pkgB--env.sh" ]
}

@test "link__apply omits redundant package for root-level profile.d and applies normal naming to load-manifest.sh" {
  source "${REPO_ROOT}/lib/source.sh"
  sources_file="${XDG_CONFIG_HOME}/shimmer/sources.list"
  mkdir -p "${XDG_CONFIG_HOME}/shimmer" "${TEST_DIR}/target/profile.d"

  overlay_dir="${TEST_DIR}/iterm-utils"
  same_name_root="${TEST_DIR}/myroot"
  mkdir -p "${overlay_dir}/profile.d" "${overlay_dir}/bin" "${same_name_root}/myroot/profile.d" "${same_name_root}/bin"
  touch "${overlay_dir}/profile.d/iterm2.sh" "${overlay_dir}/profile.d/load-manifest.sh" "${overlay_dir}/bin/imgcat"
  touch "${same_name_root}/myroot/profile.d/sub.sh" "${same_name_root}/bin/barecmd"

  # Simulate stale legacy loader symlink owned by a configured source
  ln -s "../../iterm-utils/profile.d/load-manifest.sh" "${TEST_DIR}/target/profile.d/shimmer--load-manifest.sh"

  cat <<EOF >"${sources_file}"
[sources]
path=${overlay_dir} sequence=20 as=iterm-utils
path=${same_name_root} sequence=50
EOF

  root_pfx="${TEST_DIR##*/}-myroot"
  run link__apply "" "${TEST_DIR}/target" "bin profile.d"
  [ "$status" -eq 0 ]

  # Root-level profile.d omits package; load-manifest.sh uses standard namespacing and stale legacy link is pruned
  [ -L "${TEST_DIR}/target/profile.d/20--iterm-utils--iterm2.sh" ]
  [ ! -L "${TEST_DIR}/target/profile.d/20--iterm-utils--iterm-utils--iterm2.sh" ]
  [ -L "${TEST_DIR}/target/profile.d/20--iterm-utils--load-manifest.sh" ]
  [ ! -L "${TEST_DIR}/target/profile.d/shimmer--load-manifest.sh" ]

  # Sub-package sharing root basename still retains its package segment
  [ -L "${TEST_DIR}/target/profile.d/50--${root_pfx}--myroot--sub.sh" ]

  # Root overlays use bare basenames; default prefix leaves unique bin bare
  [ -L "${TEST_DIR}/target/bin/imgcat" ]
  [ -L "${TEST_DIR}/target/bin/barecmd" ]
}

@test "link__apply prunes superseded symlink names on upgrade or sequence and prefix updates" {
  source "${REPO_ROOT}/lib/source.sh"
  sources_file="${XDG_CONFIG_HOME}/shimmer/sources.list"
  mkdir -p "${XDG_CONFIG_HOME}/shimmer" "${TEST_DIR}/target/profile.d"

  src_dir="${TEST_DIR}/work"
  mkdir -p "${src_dir}/git/profile.d"
  touch "${src_dir}/git/profile.d/aliases.sh"

  # Simulate legacy unsequenced symlink pointing to same target file
  ln -s "../../work/git/profile.d/aliases.sh" "${TEST_DIR}/target/profile.d/git--aliases.sh"

  cat <<EOF >"${sources_file}"
[sources]
path=${src_dir} sequence=10 prefix=oldpfx
EOF

  run link__apply "" "${TEST_DIR}/target" "profile.d"
  [ "$status" -eq 0 ]
  [ ! -L "${TEST_DIR}/target/profile.d/git--aliases.sh" ]
  [ -L "${TEST_DIR}/target/profile.d/10--oldpfx--git--aliases.sh" ]

  # Update sequence from 10 -> 80 and prefix from oldpfx -> newpfx
  cat <<EOF >"${sources_file}"
[sources]
path=${src_dir} sequence=80 prefix=newpfx
EOF

  run link__apply "" "${TEST_DIR}/target" "profile.d"
  [ "$status" -eq 0 ]
  [ ! -L "${TEST_DIR}/target/profile.d/10--oldpfx--git--aliases.sh" ]
  [ -L "${TEST_DIR}/target/profile.d/80--newpfx--git--aliases.sh" ]
}

@test "_link__pad_width returns minimum width 2 and widens for 3-digit sequences" {
  run _link__pad_width ""
  [ "$status" -eq 0 ]
  [ "$output" = "2" ]

  run _link__pad_width "$(printf '/src/a\t5\t-\t0\n/src/b\tinvalid\t-\t0\n')"
  [ "$status" -eq 0 ]
  [ "$output" = "2" ]

  run _link__pad_width "$(printf '/src/a\t5\t-\t0\n/src/b\t120\t-\t0\n')"
  [ "$status" -eq 0 ]
  [ "$output" = "3" ]
}

@test "_link__validate_plan accepts unique destinations and rejects conflicts" {
  run _link__validate_plan "$(printf '/tgt/bin/a\t/src1/pkg/bin/a\n/tgt/bin/b\t/src2/pkg/bin/b\n')"
  [ "$status" -eq 0 ]

  run --separate-stderr _link__validate_plan "$(printf '/tgt/bin/dup\t/src1/pkg/bin/dup\n/tgt/bin/dup\t/src2/pkg/bin/dup\n')"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"/src1/pkg/bin/dup"* ]]
  [[ "$stderr" == *"/src2/pkg/bin/dup"* ]]
  [[ "$stderr" == *"prefix="* ]]
}
