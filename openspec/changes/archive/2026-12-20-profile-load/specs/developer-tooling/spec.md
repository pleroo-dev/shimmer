# Spec Delta

## MODIFIED Requirements

### Requirement: Shfmt Code Formatting

The codebase SHALL provide POSIX `shfmt` formatting and check tasks for the maintained shell sources (`lib/*.sh`, `scripts/*.sh`, and sandbox scripts). Neither task SHALL format or check the generated `bin/shimmer` directly; its consistency SHALL be verified by comparing a fresh build.

#### Scenario: Verifying shell formatting
- **WHEN** the shell formatting check runs
- **THEN** it checks maintained library, script, and sandbox sources without modifying or formatting the standalone bundle
