# 04 — Manifest Loader & Debug Telemetry

Self-hosts `/opt/shimmer` alongside a sample profile script, runs
`shimmer profile-load` with `SHIMMER_DEBUG_MODE=timed`, and demonstrates
integrity verification in `halt` mode.

## Try It

```sh
# Bash 4+, Zsh, ksh93:
SHIMMER_DEBUG_MODE=timed . <(shimmer profile-load)

# POSIX sh, dash, mksh, yash, macOS Bash 3.2:
SHIMMER_DEBUG_MODE=timed eval "$(shimmer profile-load)"

printf 'SANDBOX_APP_LOADED=%s\n' "${SANDBOX_APP_LOADED:-}"
echo '# tamper' >> ~/sources/demo/app/profile.d/init.sh
SHIMMER_INTEGRITY_MODE=halt . <(shimmer profile-load)
```
