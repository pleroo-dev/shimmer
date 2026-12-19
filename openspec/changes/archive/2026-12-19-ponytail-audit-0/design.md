# Design

## Context

See [proposal.md](proposal.md) for motivation. The CLI and startup loader both accept `SHIMMER_MANIFEST_DIR`, but neither derives a manifest directory from `--target-dir`. The CLI can also use `--state-dir`, which the loader does not see. `sources.list` is separate and lives under `XDG_CONFIG_HOME` by default.

## Goals / Non-Goals

- **Goals:** Give readers a reproducible custom-install example, make the tutorial safe to try alongside a normal install, and leave one canonical spec baseline for already approved behavior.
- **Non-Goals:** Change the defaults, make `apply` safe in the audit's known edge cases, make manifest updates atomic, or change how startup signatures are verified.

## Decisions

1. **Isolate the tutorial, and show the writer/loader pair explicitly.** Use a fresh temporary workspace with a separate `XDG_CONFIG_HOME`, `XDG_STATE_HOME`, target, and explicit `SHIMMER_MANIFEST_DIR`. Run the example in a subshell so exported settings do not leak. Put `dir add` and `dir rm` before their options. Use a named source prefix in the example so its expected `profile.d` link name does not depend on temporary-directory naming. In the README, show the matching manifest setting in both the custom-install command and its startup-loader invocation; note separately that changing the manifest path does not isolate the source registry. A new automatic target-to-manifest mapping is unnecessary for this change.
2. **Describe the integrity boundary in plain language.** Say that Shimmer records a non-cryptographic `cksum` for files within the configured threshold and that the loader currently uses modification time and size to decide when to re-read those files. Above the threshold it records metadata only. Explain that `SHIMMER_CI=1` explicitly permits auto-update for an applicable CI run; it does not authenticate a runner. Keep the intended verification contract intact and do not claim the known shortcut satisfies full re-verification.
3. **Consolidate the completed deltas without replaying them.** Use this change's three deltas as the reconciliation record. Carry over applicable scenarios from `adjust-links` and `harden-stat-binary-detection` while retaining unaffected scenarios from the canonical specs. Keep normative behavior separate from known implementation mismatches. In particular, the compiler invokes its signature helper in a command substitution, so a detected `stat` flag does not persist across file entries at the compile-loop level; do not claim end-to-end compiler caching is verified. Do not replace the existing sidecar format or weaken external-entry preservation to describe current bugs.

## Risks / Trade-offs

- **[Risk]** An example changes real shell startup files or registers a source in the user's normal registry. **Mitigation:** Keep it within a disposable workspace and run startup checks in a child shell with explicit environment values.
- **[Risk]** Syncing an older delta after the consolidated one drops or duplicates requirements. **Mitigation:** Compare requirements by heading and scenario; do not blindly re-sync the two completed changes. If archived later, verify their deltas are already incorporated before skipping their spec sync.
- **[Risk]** A docs edit presents an audit gap as a feature or as fixed. **Mitigation:** Keep behavior notes factual, preserve existing safety guarantees in the specs, and keep runtime repairs out of this change.

## Migration Plan

No runtime or on-disk migration. Publish the documentation and reconcile the main specs through the normal spec-sync or archive step. Rollback is a docs/spec revert.
