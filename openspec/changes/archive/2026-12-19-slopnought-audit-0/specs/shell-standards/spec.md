# Spec Delta

## REMOVED Requirements

### Requirement: API documentation with shdoc

**Reason**: `shdoc` is retired from the toolchain and never integrated into CI or release tasks.
**Migration**: Continue using concise `@description` / `@arg` / `@return` comments on public library functions without requiring `shdoc` tooling.
