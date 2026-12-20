#!/bin/sh
set -eu

test -L "${HOME}/.config/shimmer/refactor/vendor/bin/deploy"
test -L "${HOME}/.local/bin/deploy"
test "$(deploy)" = "deploy-ok"
test -L "${HOME}/.local/profile.d/50--vendor--env.sh"
test -f "${HOME}/external/vendor-tools/deploy-helper.sh"
test ! -L "${HOME}/external/vendor-tools/deploy-helper.sh"
printf '03-refactor-overlay verified.\n'
