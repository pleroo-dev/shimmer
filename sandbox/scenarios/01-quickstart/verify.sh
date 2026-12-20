#!/bin/sh
set -eu

bin_link="${HOME}/.local/bin/demo--my-pkg--hello"
prof_link="${HOME}/.local/profile.d/50--demo--my-pkg--env.sh"

test -L "${bin_link}"
test -L "${prof_link}"
test "$(demo--my-pkg--hello)" = "Hello from Shimmer package!"

case "$(readlink "${prof_link}")" in
  /*)
    printf 'Expected relative symlink, got: %s\n' "$(readlink "${prof_link}")" >&2
    exit 1
    ;;
esac

shimmer dir rm "${HOME}/sources/demo"
test ! -e "${bin_link}" && test ! -L "${bin_link}"
test ! -e "${prof_link}" && test ! -L "${prof_link}"
printf '01-quickstart verified.\n'
