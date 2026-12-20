# 04 — Manifest Loader & Debug Telemetry

Self-hosts `/opt/shimmer` alongside a sample profile script, runs
`shimmer--load-manifest.sh` with `SHIMMER_DEBUG_MODE=timed`, and demonstrates
integrity verification in `halt` mode.

## Try It

```sh
SHIMMER_DEBUG_MODE=timed . ~/.local/profile.d/shimmer--load-manifest.sh
printf 'SANDBOX_APP_LOADED=%s\n' "${SANDBOX_APP_LOADED:-}"
echo '# tamper' >> ~/sources/demo/app/profile.d/init.sh
SHIMMER_INTEGRITY_MODE=halt . ~/.local/profile.d/shimmer--load-manifest.sh
```
