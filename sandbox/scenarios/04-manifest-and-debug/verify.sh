#!/bin/sh
set -eu

test -L "${HOME}/.local/bin/shimmer"
test ! -e "${HOME}/.local/profile.d/shimmer--load-manifest.sh"
test -L "${HOME}/.local/profile.d/50--demo--app--init.sh"

timed_out="$(eval "$(SHIMMER_DEBUG_MODE=timed shimmer profile-load)")"
printf '%s\n' "${timed_out}"
case "${timed_out}" in
  *"cksum]"*"load]"*"total]"*) ;;
  *)
    printf 'Expected timed telemetry summary in output\n' >&2
    exit 1
    ;;
esac

# Verify evaluating stream sets exported env variable cleanly
unset SANDBOX_APP_LOADED
eval "$(shimmer profile-load)"
test "${SANDBOX_APP_LOADED:-}" = "yes"

# Verify integrity halt rejects tampered profile script
printf '# tampered\n' >>"${HOME}/sources/demo/app/profile.d/init.sh"
# shellcheck disable=SC2016 # Expanded by the child shell invocation.
if "${SHELL:-/bin/sh}" -c 'eval "$(SHIMMER_INTEGRITY_MODE=halt shimmer profile-load)"' >/dev/null 2>&1; then
  printf 'Expected integrity halt on tampered script\n' >&2
  exit 1
fi

printf '04-manifest-and-debug verified.\n'
