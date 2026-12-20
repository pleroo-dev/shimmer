# Design

## Context

See [proposal.md](proposal.md) for the failure and motivation. `release.yml`
checks out full history before preparing releases, while ordinary CI uses a
shallow checkout. In `next-version.sh`, `--last-tag` overrides the numeric base
but also supplies the default lower bound for scanning breaking commits. That
explains why the same test behaves differently across the two workflows.

## Goals / Non-Goals

**Goals:** Make the version suite independent of the actual checkout and make
the release preflight usable both locally and in CI without writing release
artifacts.

**Non-Goals:** Changing the version scheme, requiring local hooks, automating
local commits or tags, or replacing the publication gate.

## Decisions

1. **Use the existing test fixture.** Run the same-month case inside
   `init_test_repo` with its baseline tag and a subsequent non-breaking commit.
   Audit the other arithmetic cases for implicit access to caller history and
   give them an isolated fixture or an explicit empty history range. Keep
   separate fixture-backed tests for real breaking-commit detection. Changing
   the meaning of `--last-tag` just to make the failing test pass would risk
   breaking legitimate callers.
2. **Reuse the version calculator and the bundle verifier.** Expose one POSIX
   preflight through mise and call it in CI. Use `next-version.sh` as the sole
   source of version rules, exposing the selected tag and accepting a mainline
   ref as needed while preserving existing defaults and output for existing
   callers. Scan history through that ref, not through the candidate Release PR.
   Require a usable, reachable base tag and complete history. Allow no-tag
   calculation only with explicit baseline intent; never fetch implicitly.
3. **Compare the proposed release, not just its files against one another.**
   Take the intended PR title as an explicit input locally and the actual
   title from the event in CI. Check the exact release title against the
   expected tag; compare its bare version with `VERSION`, check the newest
   release heading in `CHANGELOG.md`, and run `scripts/build.sh --check` so the
   tracked executable matches a fresh build. The local task checks the working
   tree without staging anything; the documented workflow is to run it and
   stage the checked files together. No second bump command or commit hook is
   needed.
4. **Use authoritative inputs in Release PR CI.** Scope the job to PRs
   targeting `main` from the repository's own `release/next` branch when
   identified by the existing `release` label or reserved release title
   prefix. A feature PR from that branch alone must not trigger the check.
   Fetch complete history and tags for this job only, using the target base
   commit for version calculation. Recheck on changes to commits, title,
   release identification, or calculation metadata. Record a strict boolean
   breaking override in the generated PR metadata so validation can replay the
   existing manual prepare option; never infer it from the candidate version.
   Validate event inputs as data, and give the CI check no publication
   permissions. Use the existing UTC month policy; if a Release PR goes stale,
   regenerate it instead of accepting an old candidate based on its title.

## Risks / Trade-offs

- **A complete local clone can still have stale tags or `main`.** Report the
  selected ref and base tag, document how to refresh them before local
  validation, and let CI with fetched GitHub refs be authoritative.
- **Read-only checks don't repair drift.** Point failures back to automated
  preparation rather than letting the guard silently rebuild or rewrite the
  candidate.
- **A release PR may already be open during rollout.** Regenerate it with the
  updated prepare workflow so override metadata and artifacts come from the
  same run.

## Migration Plan

Land the isolated tests and preflight with the workflow and contributor docs.
Let the next normal prepare run regenerate the Release PR using the published
baseline tag. Review and merge it through the existing gates; no retagging or
manual correction of `VERSION` is needed. If the new check must be rolled back,
remove its workflow wiring without changing any published release.
