#!/bin/sh
set -eu

test -L "${HOME}/.local/profile.d/shimmer--load-manifest.sh"
test -L "${HOME}/.local/profile.d/50--demo--app--init.sh"

# shellcheck disable=SC1091 # Linked at runtime under HOME/.local/profile.d.
timed_out="$(SHIMMER_DEBUG_MODE=timed . "${HOME}/.local/profile.d/shimmer--load-manifest.sh")"
printf '%s\n' "${timed_out}"
case "${timed_out}" in
  *"cksum]"*"load]"*"total]"*) ;;
  *)
    printf 'Expected timed telemetry summary in output\n' >&2
    exit 1
    ;;
esac

# Verify sourcing sets exported env variable cleanly
unset SANDBOX_APP_LOADED
# shellcheck disable=SC1091 # Linked at runtime under HOME/.local/profile.d.
. "${HOME}/.local/profile.d/shimmer--load-manifest.sh"
test "${SANDBOX_APP_LOADED:-}" = "yes"

# Verify integrity halt rejects tampered profile script
printf '# tampered\n' >>"${HOME}/sources/demo/app/profile.d/init.sh"
# shellcheck disable=SC2016 # Expanded by the child shell invocation.
if "${SHELL:-/bin/sh}" -c 'SHIMMER_INTEGRITY_MODE=halt . "${HOME}/.local/profile.d/shimmer--load-manifest.sh"' >/dev/null 2>&1; then
  printf 'Expected integrity halt on tampered script\n' >&2
  exit 1
fi

printf '04-manifest-and-debug verified.\n'
