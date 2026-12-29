# Changelog

User-visible changes appear here, newest first. For older entries, see
`git log -p -- CHANGELOG.md`. The [size limit](CONTRIBUTING.md#changelog) is 8 KiB.

## Unreleased

### Added

- The [Language CLI](language/) lowers `BUILD.sangulum` to JSON, applies
  typed edits and checks graph impact and merge obligations.

- `verify TARGET --keep-outputs NAME` keeps independent, writable
  executables after a successful verification.
- Concurrent `verify` requests can share eligible builds. A request that
  picks up a verified result after a miss reports `joined`.
- `verify` can reuse eligible local builds. Reports explain each build
  decision. Tests still run on every request.
- Define Blood targets and their dependencies in `sangulum-build.json`.
  Run `plan` to inspect build and test commands before executing them.
- Use `affected` to list targets touched by an edit and `explain` to trace
  the shortest dependency path to a particular target.
- Check the Engine with `engine` and run `verify` in separate workspaces.
  Reports include skipped actions, failures and hashes of successful builds.
- Request versioned JSON with `--json` on all five commands.

### Changed

- Both packages and the supported build cache recipe now use Blood 0.0.26.

### Fixed

- `verify` now rejects state inside separate or shared Git directories
  even when their paths contain surrounding whitespace or `gitdir: ` text.
- `verify` now reports `cleanup_failed` when successful checks leave a
  workspace behind. A failed check keeps its error code and action report.
