#!/bin/sh
set -eu

shimmer dir add /opt/shimmer sequence=10
shimmer dir add "${HOME}/sources/demo" sequence=50 prefix=demo

eval "$(SHIMMER_DEBUG_MODE=timed shimmer profile-load)"
printf 'SANDBOX_APP_LOADED=%s\n' "${SANDBOX_APP_LOADED:-no}"
