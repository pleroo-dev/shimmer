#!/bin/sh
set -eu

shimmer dir add "${HOME}/sources/demo" sequence=50 prefix=demo
demo--my-pkg--hello
ls -l "${HOME}/.local/profile.d/50--demo--my-pkg--env.sh"
shimmer list
