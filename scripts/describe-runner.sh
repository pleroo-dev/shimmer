#!/bin/sh
set -eu

# Detect execution origin
if test -n "${GITHUB_ACTIONS:-}"; then
  origin="GitHub Actions (${RUNNER_NAME:-runner})"
else
  origin="Local Workstation (${USER:-user}@$(uname -n 2>/dev/null || echo "localhost"))"
fi

# Detect CPU architecture and emulation
host_arch="${SHIMMER_HOST_ARCH:-$(uname -m)}"
cont_arch="$(uname -m)"

norm_host="${host_arch}"
case "${host_arch}" in
  arm64 | aarch64) norm_host="arm64" ;;
  x86_64 | amd64) norm_host="x86_64" ;;
esac

norm_cont="${cont_arch}"
case "${cont_arch}" in
  arm64 | aarch64) norm_cont="arm64" ;;
  x86_64 | amd64) norm_cont="x86_64" ;;
esac

if test "${norm_host}" != "${norm_cont}"; then
  emulation="YES (Emulated: host=${host_arch} container=${cont_arch})"
else
  emulation="No (Native execution: ${cont_arch})"
fi

# Detect cgroups
if test -f /sys/fs/cgroup/cgroup.controllers; then
  cgroup="v2"
elif test -d /sys/fs/cgroup; then
  cgroup="v1"
else
  cgroup="unknown"
fi

# Gather CPU count
if test -r /proc/cpuinfo; then
  cpus="$(grep -c '^processor' /proc/cpuinfo 2>/dev/null || echo "1")"
elif command -v sysctl >/dev/null 2>&1; then
  cpus="$(sysctl -n hw.ncpu 2>/dev/null || echo "1")"
else
  cpus="1"
fi

# Gather memory total in MiB
if test -r /proc/meminfo; then
  mem_kb="$(grep 'MemTotal:' /proc/meminfo 2>/dev/null | awk '{print $2}' || echo "0")"
  mem_mib="$((mem_kb / 1024))"
elif command -v sysctl >/dev/null 2>&1; then
  mem_bytes="$(sysctl -n hw.memsize 2>/dev/null || echo "0")"
  mem_mib="$((mem_bytes / 1024 / 1024))"
else
  mem_mib="unknown"
fi

# Check workspace permissions
mount_perms="rw"
probe_file=".runner_test_probe_$$"
if ! touch "${probe_file}" 2>/dev/null; then
  mount_perms="ro (ERROR: read-only)"
else
  rm -f "${probe_file}" 2>/dev/null || true
fi

# Count shell environments available under /opt
shell_count=0
if test -d /opt; then
  shell_count="$(find /opt -maxdepth 3 -name bin -type d 2>/dev/null | wc -l | tr -d ' ' || echo "0")"
fi

# Inspect active umask
current_umask="$(umask)"

# Toolchain versions
mise_ver="$(mise --version 2>/dev/null || echo "not found")"
bats_ver="$(bats --version 2>/dev/null || (command -v mise >/dev/null 2>&1 && mise exec -- bats --version 2>/dev/null) || echo "not found")"

# Tested shell versions (from curated manifest or discovered /opt shells)
manifest_file="${SHIMMER_MANIFEST_FILE:-/opt/shvr/manifest.txt}"
shells_list=""
if test -f "${manifest_file}"; then
  shells_list="$(awk -F/ '{print $3}' "${manifest_file}" 2>/dev/null | tr '\n' ' ' | sed 's/[[:space:]]*$//')"
fi

cat <<EOF
================================================================================
                         RUNNER ENVIRONMENT PROFILE
================================================================================
[RUNNER CONTEXT]
  Origin:             ${origin}
  Architecture:       ${cont_arch}
  Emulation Active:   ${emulation}

[CONTAINER RUNTIME]
  Kernel:             $(uname -s) $(uname -r)
  Cgroup Version:     ${cgroup}
  CPUs Available:     ${cpus} cores
  Memory Total:       ${mem_mib} MiB
  User / Umask:       uid=$(id -u) gid=$(id -g) | umask=${current_umask}
  Workspace Mount:    $(pwd) [${mount_perms}]

[TOOLCHAIN SPECS]
  Mise Version:       ${mise_ver}
  Bats Version:       ${bats_ver}
  Shell Environments: ${shell_count} found under /opt
EOF

if test -n "${shells_list}"; then
  printf '\n[TESTED SHELL VERSIONS]\n'
  awk -F/ '{print $3}' "${manifest_file}" 2>/dev/null | awk -F_ '
    {
      fam = $1;
      ver = $2;
      for (i = 3; i <= NF; i++) {
        ver = ver "_" $i;
      }
      if (fam in fam_list) {
        fam_list[fam] = fam_list[fam] ", " ver;
      } else {
        fam_order[order_count++] = fam;
        fam_list[fam] = ver;
      }
    }
    END {
      for (j = 0; j < order_count; j++) {
        f = fam_order[j];
        printf "  %-10s: %s\n", f, fam_list[f];
      }
    }
  '
fi

printf '================================================================================\n'
