# 02 — Collisions & External Preservation

Demonstrates two Shimmer collision behaviors in one run:

- Internal collision: `alpha/bin/tool` and `beta/bin/tool` both fall back to
  package-prefixed names (`alpha--tool` and `beta--tool`).
- External preservation: an unmanaged `~/.local/bin/greet` executable is left
  untouched while the incoming package links as `alpha--greet`.

## Try It

```sh
ls -l ~/.local/bin
greet
alpha--greet
alpha--tool
beta--tool
```
