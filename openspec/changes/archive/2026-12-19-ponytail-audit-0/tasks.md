# Tasks

## 1. Correct the user documentation

- [x] 1.1 Update `README.md` with a custom-target example that sets the same distinct `SHIMMER_MANIFEST_DIR` for the CLI and the startup loader. Explain that the target does not select a manifest, that the registry is separate, and that `--state-dir` alone does not configure the loader. Run the example in a temporary workspace and verify the custom loader uses its manifest without modifying the default install's files.
- [x] 1.2 Update the `docs/index.html` tutorial to use isolated config, state, manifest, and target paths; put the `dir` verb before its options; and show the actual command and profile link names. Run the displayed steps in a disposable workspace and verify the command runs, the expected profile link exists, and cleanup leaves the normal registry untouched.
- [x] 1.3 Align the README and site on the checksum threshold, the loader's current metadata shortcut, and the CI auto-update opt-in. Check the wording against the manifest writer and loader and run the repo's Markdown lint on the edited README. Do not describe `cksum` as cryptographic or the CI flag as authentication.

## 2. Verify spec reconciliation

- [x] 2.1 Compare the three consolidated deltas with the main specs and the completed `adjust-links` and `harden-stat-binary-detection` deltas. Confirm unrelated requirements, safety guarantees, and scenarios are retained, and run `openspec validate ponytail-audit-0 --strict`.

## Workflow follow-up

- Sync or archive this consolidated delta through the normal OpenSpec workflow, then run `openspec validate --specs --strict` and confirm the revised requirements appear once in the main specs.
- If archiving the two older changes separately, confirm their relevant requirements are incorporated first. Do not replay their deltas over the consolidated specs.
