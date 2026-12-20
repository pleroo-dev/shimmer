# Spec Delta

## MODIFIED Requirements

### Requirement: Built-In Walkthrough Scenarios and Self-Testing

The sandbox image SHALL bundle four starter scenarios (`01-quickstart`, `02-collisions`, `03-refactor-overlay`, `04-manifest-and-debug`) aligned with the documentation tutorial and stage `/opt/shimmer/bin/shimmer` so both immediate CLI usage and self-hosting work out of the box. Scenario `04-manifest-and-debug` SHALL demonstrate `shimmer profile-load` with `SHIMMER_DEBUG_MODE=timed` and `SHIMMER_INTEGRITY_MODE=halt`.

#### Scenario: Verifying built-in walkthrough scenarios
- **WHEN** `--verify` runs against `01-quickstart`, `02-collisions`, `03-refactor-overlay`, and `04-manifest-and-debug`
- **THEN** each scenario exits zero with its expected symlink, warning, overlay, or `profile-load` integrity assertions satisfied

#### Scenario: Self-hosting shimmer inside scenarios
- **WHEN** a scenario runs `shimmer dir add /opt/shimmer`
- **THEN** `bin/shimmer` is linked into `/sandbox/.local/bin/shimmer` cleanly without requiring `profile.d/load-manifest.sh`
