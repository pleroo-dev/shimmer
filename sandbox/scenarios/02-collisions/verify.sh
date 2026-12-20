#!/bin/sh
set -eu

test ! -e "${HOME}/.local/bin/tool" && test ! -L "${HOME}/.local/bin/tool"
test -L "${HOME}/.local/bin/alpha--tool"
test -L "${HOME}/.local/bin/beta--tool"
test "$(alpha--tool)" = "alpha"
test "$(beta--tool)" = "beta"

test -f "${HOME}/.local/bin/greet" && test ! -L "${HOME}/.local/bin/greet"
test "$(greet)" = "external-greet"
test -L "${HOME}/.local/bin/alpha--greet"
test "$(alpha--greet)" = "shimmer-greet"
printf '02-collisions verified.\n'
