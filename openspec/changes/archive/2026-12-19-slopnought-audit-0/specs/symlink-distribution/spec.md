# Spec Delta

## MODIFIED Requirements

### Requirement: Operation Modes (Apply, Cksum, Remove, and List)

The script SHALL support `apply` (default) to create and update symlinks, `cksum` to record target signatures and compile session manifest, `remove` (with aliases `rm` and `r`) to prune managed symlinks, and `list` (with aliases `ls` and `l`) to output sorted directory names from which shimmer will process content alongside configured source roots.

#### Scenario: Default apply mode
- **WHEN** `shimmer` is executed without `--mode`
- **THEN** it executes in apply mode, creating managed relative symlinks

#### Scenario: Remove mode pruning
- **WHEN** `shimmer --mode=remove` is executed
- **THEN** it inspects the target category directories and removes only symlinks whose canonical targets resolve inside configured source directories

#### Scenario: Remove mode preserving external entries
- **WHEN** `shimmer --mode=remove` is executed and an external file or symlink exists in target
- **THEN** the external file or external symlink is left unmodified

#### Scenario: Remove mode across multiple configured sources
- **WHEN** `sources.list` contains multiple source roots and `shimmer remove` runs without `--source-dir` or `SHIMMER_SOURCE_DIR`
- **THEN** managed symlinks pointing into any configured source root are removed while external entries remain untouched

#### Scenario: Remove mode scoped to explicit --source-dir
- **WHEN** `sources.list` contains multiple source roots and `shimmer --source-dir=/path/to/one remove` is executed
- **THEN** only symlinks pointing into `/path/to/one` are removed and symlinks from other configured sources remain intact

#### Scenario: Cksum mode manifest compilation
- **WHEN** `shimmer --mode=cksum` is executed
- **THEN** it scans existing targets and publishes `manifest.tsv` in the selected manifest directory without creating or deleting symlinks

#### Scenario: List mode output
- **WHEN** `shimmer list`, `shimmer ls`, or `shimmer l` is executed
- **THEN** candidate package directory names beneath configured source roots are printed to stdout in sorted order, excluding hidden and underscore-prefixed directories

#### Scenario: List mode preserves wildcard category operands without glob expansion
- **WHEN** `shimmer list '*'` runs in a directory containing files
- **THEN** `*` is treated as a literal category name without expanding filenames from the working directory
