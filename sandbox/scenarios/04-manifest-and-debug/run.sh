#!/bin/sh
set -eu

shimmer dir add /opt/shimmer sequence=10
shimmer dir add "${HOME}/sources/demo" sequence=50 prefix=demo

# shellcheck disable=SC1091 # Linked at runtime under HOME/.local/profile.d.
SHIMMER_DEBUG_MODE=timed . "${HOME}/.local/profile.d/shimmer--load-manifest.sh"
printf 'SANDBOX_APP_LOADED=%s\n' "${SANDBOX_APP_LOADED:-no}"
