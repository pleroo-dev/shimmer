# 01 — Quickstart

Mirrors the getting-started tutorial from `docs/index.html`: registers a sample
package source with `sequence=50 prefix=demo`, runs the linked command, and
inspects the generated relative symlinks under `~/.local/`.

## Try It

```sh
shimmer list
ls -l ~/.local/bin ~/.local/profile.d
demo--my-pkg--hello
shimmer dir rm "${HOME}/sources/demo"
```
