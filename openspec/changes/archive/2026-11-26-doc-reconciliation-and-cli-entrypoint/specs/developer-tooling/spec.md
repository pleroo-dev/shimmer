# Spec Delta

## MODIFIED Requirements

### Requirement: Modular Executable Bundling Build Task

The project configuration SHALL define a `build` task in `.mise.toml` that compiles getoptions option parsers and bundles modular library files from `lib/` (including `lib/main.sh`) into the standalone executable `bin/shimmer`.

#### Scenario: Building standalone shimmer executable
- **WHEN** a contributor executes `mise run build`
- **THEN** option parsers are embedded and library modules are concatenated into a standalone executable at `bin/shimmer` with executable permissions
