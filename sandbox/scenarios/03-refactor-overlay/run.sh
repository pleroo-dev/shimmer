#!/bin/sh
set -eu

shimmer refactor \
  --as=vendor \
  --bin="${HOME}/external/vendor-tools/deploy-helper.sh:deploy" \
  --profile="${HOME}/external/vendor-tools/env.sh"

deploy
ls -l "${HOME}/.local/bin/deploy" "${HOME}/.local/profile.d/50--vendor--env.sh"
