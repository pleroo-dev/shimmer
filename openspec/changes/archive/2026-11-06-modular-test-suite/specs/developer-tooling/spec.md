# Spec Delta: developer-tooling

## MODIFIED Requirements

### Requirement: Bats Unit and Integration Testing

The project SHALL maintain an automated test suite organized into modular
domain-specific Bats files sharing a common helper (`test_helper.bash`),
covering target directory defaults, package discovery, category selection,
namespacing, collision fallback, self-hosting, external file coexistence,
options parsing, modes, and process locking.

#### Scenario: Running test suite

- **WHEN** `bats` is executed against the test directory
- **THEN** all tests execute and pass with zero failures

#### Scenario: Running domain-specific test file

- **WHEN** a contributor executes `bats` against a single modular `.bats` file
- **THEN** only that domain's tests execute and report status independently
