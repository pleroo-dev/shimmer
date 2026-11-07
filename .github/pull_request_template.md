# Pull Request

## Summary

Provide a concise summary of the changes proposed in this pull request.

## Motivation & Context

Explain the motivation, problem solved, or feature enabled by this pull request.

## Pull Request Checklist

Please verify the following before requesting review:

- [ ] All Bats tests pass locally (`mise run test`).
- [ ] New unit or integration tests added in `test/shimmer.bats` for new
  behaviors or bugfixes.
- [ ] Code passes ShellCheck static analysis without warnings (`mise run lint`).
- [ ] Code adheres to POSIX formatting standards (`mise run lint:fmt`).
- [ ] Markdown documentation and specs pass linting (`mise run lint:md`).
- [ ] OpenSpec change proposed/updated, or request maintainer assistance to
  formalize specification deltas.
