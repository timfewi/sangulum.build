# Changelog

User-visible changes appear here, newest first. For older entries, see
`git log -p -- CHANGELOG.md`. The [size limit](CONTRIBUTING.md#changelog) is 8 KiB.

## Unreleased

## [0.0.8] - 2026-12-31

### Changed

- Commands use the whole machine. Two of them with two threads each ran at a time, now it is one for every
  two CPUs, up to 8, each with as many threads, but at least 2. `SANGULUM_BUILD_CPUS`
  [replaces the number of CPUs](docs/cli.md#concurrent-requests).

## [0.0.7] - 2026-12-31

### Changed

- Blood builds and tests keep compiled objects between requests in a private `blood-cache/`
  directory of 1 GiB. After an edit only the affected modules
  [compile again](docs/cli.md#build-reuse). The programs are the same bytes, and all tests still run.

## [0.0.6] - 2026-12-31

### Added

- `sangulum-lang add_input` declares a new file for one target if a host grants it. It picks the file list or
  the manifest that needs the entry and [prints the new text](docs/language/WORKFLOW.md#edit-a-manifest) as JSON.
- `sangulum-lang merge` judges branches that add inputs. Before, the first new file made the
  answer inconclusive.

## [0.0.5] - 2026-12-31

### Added

- `list "src/queue.files"` in `inputs` stands for every file that a [file list](docs/cli.md#tests-and-file-lists)
  names. A list lies beside its files, so an edit in one directory leaves the manifest and the other
  lists alone. It works for every language, and all checks see the same targets as without it.
- `plan --json` names in `manifests` every file that declares the targets.

### Changed

- **Breaking:** The field `tests` is gone. Write `test` before the file in `inputs`, so that
  no path stands in two places.
- **Breaking:** `id`, `graph` and `add_dependency` of `sangulum-lang` take the path of the manifest
  instead of its text on stdin, because they also read its lists.

## [0.0.4] - 2026-12-31

### Added

- `sangulum-lang diff OLD NEW` shows which declarations differ between two manifests, without
  layout and order. It also names test files that no target runs any more.
- `sangulum-lang owners FILE PATH` names the targets that declare a file, its role and every
  place in the manifest. Both [print JSON](docs/language/WORKFLOW.md#compare-two-manifests) with `--json`.

## [0.0.3] - 2026-12-31

### Added

- `verify` runs up to two independent actions concurrently within the shared
  command limit. Reports and action diagnostics follow the deterministic plan.
- Repeated `sangulum verify sangulum-lang` requests reuse both eligible binaries.
  `just build` still starts two independent generations with empty caches.
- Blood and Go support [libraries and standalone test targets](docs/cli.md#libraries-and-standalone-tests).
  A shared library gets one build action. A test target needs no executable.
- `verify` keeps versioned [planning snapshots](docs/cli.md#incremental-planning).
  Use `--stats` to inspect invalidation, command counts and build hits.
- The optional field [`native`](docs/cli.md#native-code) lists what a target uses from C.
  `native ["c"]` works for Blood and Go alike. It reports undeclared C sources and headers
  and keeps commands from reading other files of the host. `plan --json` repeats the list.

### Changed

- **Breaking:** The rule `cgo-program` is gone. Use `go-program` with
  `native ["c", "sqlite3"]`, or `native ["c"]` without SQLite.
- **Breaking:** The variables for C belong to no language any more. `SANGULUM_CGO_CC` is
  now `SANGULUM_CC`, `SANGULUM_CGO_SQLITE_INCLUDE` and `SANGULUM_CGO_SQLITE_LIB` are
  `SANGULUM_SQLITE3_INCLUDE` and `SANGULUM_SQLITE3_LIB`. `SANGULUM_C_V1_PATH` replaces
  `SANGULUM_CGO_V1_PATH` and is added to the search path of the language.

### Fixed

- Go assembly in a package without CGo is assembled again after a change to a header of
  another directory. Before, a target that uses C kept the old object.
- `verify --stats` keeps its counters when an action and the cleanup of its workspace both fail.
- Blood sources with an attribute or a native declaration behind a string or character on
  the same line are no longer taken for closed, so `verify` builds them again.

## [0.0.2] - 2026-12-30

### Added

- `blood-program` builds and tests [workspaces](docs/cli.md#blood-workspaces) with several
  packages, including native code and members in Git submodules. Declare `workspace.blood`
  and the files of every member. `verify` never reuses these builds.
- `profile "release"` builds a Blood program with `--release`. Without it, targets
  keep using `--dev`.
- `cgo-program` builds and tests Go with a C compiler and SQLite. Eligible
  requests share Go packages, C objects and verified executables across workspaces.
  Headers, libraries, embedded data and linker options affect reuse. Tests
  still run on every request.
- Build and test Go programs with `go-program`. Blood and Go targets can
  share a manifest. Go builds reuse eligible executables and compiler
  results. Editing a Go test alone reruns tests without rebuilding the program.
- `BUILD.sangulum` can name files and directories that no target needs in one
  `excluded` list outside of the targets.

### Changed

- If a target declares `workspace.blood`, `plan` and `verify` search all packages of the
  project for undeclared sources and require that every Blood target declares it.
  Before, directories with their own `package.blood` or `BUILD.sangulum` were skipped.
- `plan` and `verify` refuse a source file that no target declares, with the new error
  code `undeclared_source`. Before, a forgotten test did not run and `verify` still
  succeeded. Declare the file or list it in `excluded`. The search covers the languages
  that have a target and skips [some directories](docs/cli.md#excluded-files).
- The `sangulum-build` CLI and its self-build target are now `sangulum`.
  The development shell runs the Build CLI by name and selects the Engine
  through `SANGULUM_ENGINE`.

## [0.0.1] - 2026-12-30

### Added

- Sangulum Build builds and tests itself. `just build` requires that two
  generations of its programs are the same bytes.
- `sangulum-lang` formats `BUILD.sangulum`, applies granted edits and checks
  impact claims and merge obligations. Manifests can have comments.
- `nix develop` provides the Sangulum Engine for `verify`.
- `verify TARGET --keep-outputs NAME` keeps independent, writable
  executables after a successful verification.
- Concurrent `verify` requests can share eligible builds. A request that
  picks up a verified result after a miss reports `joined`.
- `verify` can reuse eligible local builds. Reports explain each build
  decision. Tests still run on every request.
- Define Blood targets and their dependencies in `BUILD.sangulum`.
  Run `plan` to inspect build and test commands before executing them.
- Use `affected` to list targets touched by an edit and `explain` to trace
  the shortest dependency path to a particular target.
- Check the Engine with `engine` and run `verify` in separate workspaces.
  Reports include skipped actions, failures and hashes of successful builds.
- Request versioned JSON with `--json` on all five commands.

### Changed

- The manifest is now `BUILD.sangulum`. To migrate `sangulum-build.json`, write
  each target as in the [reference](docs/cli.md#manifest) and rename `deps` to
  `needs`. Messages about the manifest start with its line and column.
- `language/` is part of the package. `just build` builds both programs.
- `sangulum-lang` without an operation prints its usage and exits with 2. Run
  `sangulum-lang demo` for the example.
- The package and the supported build cache recipe now use Blood 0.0.26.

### Removed

- The JSON manifest and the operations `lower` and `to-source`.

### Fixed

- `verify` now rejects state inside separate or shared Git directories
  even when their paths contain surrounding whitespace or `gitdir: ` text.
- `verify` now reports `cleanup_failed` when successful checks leave a
  workspace behind. A failed check keeps its error code and action report.
