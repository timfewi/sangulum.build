# Changelog

User-visible changes appear here, newest first. For older entries, see
`git log -p -- CHANGELOG.md`. The [size limit](CONTRIBUTING.md#changelog) is 8 KiB.

## Unreleased

## [0.0.14] - 2026-12-31

### Added

- Rust has the same rules as the other languages: `rust-program`, `rust-library` and `rust-test`
  [build and test Cargo packages](docs/manifest.md#rust-programs), also in workspaces and with vendored dependencies.
  Builds are reused, and all tests of a crate must run. The package and the
  development shell include Rust. With compilers of your own, set `SANGULUM_RUST_V1_PATH`.

## [0.0.13] - 2026-12-31

### Changed

- The package and the development shell have Sangulum Engine 0.1.3.

### Fixed

- The package works if another `tar`, `cp`, `chmod` or `find` is on `PATH`, such as those of BusyBox. It also has the
  license files.

## [0.0.12] - 2026-12-31

### Added

- `nix profile install github:timfewi/sangulum.build` [installs](docs/cli.md#installation) all programs with the
  compilers for every language. Nothing has to be set.

### Changed

- `SANGULUM_BUILD_HOME` is optional. The state goes to `sangulum-build` in `XDG_STATE_HOME` or `~/.local/state`.

## [0.0.11] - 2026-12-31

### Added

- `sangulum engine COMMAND` runs a command of the Engine and `sangulum lang COMMAND` one of `sangulum-lang`, so
  one program reaches everything. Arguments, output and exit status pass through unchanged.
- [Help](docs/cli.md) in groups with a page for each command, and `--version`. An unknown command names the
  program that has it.

### Changed

- The program of the Engine is `sangulum-engine` since its version 0.1.1. Build also finds it beside `sangulum`
  or on `PATH`, so `SANGULUM_ENGINE` is optional.
- Messages about wrong usage say "command" instead of "operation" and name the page that helps. JSON keeps the
  field `operation`.

## [0.0.10] - 2026-12-31

### Changed

- Go programs with embedded data and other files that are no sources are reused, also with vendored
  licenses. Blood and Go targets are reused even if they need a target in another language.

## [0.0.9] - 2026-12-31

### Added

- [C and C++](docs/manifest.md#c-and-c-programs) with `c-program`, `c-library` and `c-test`, and the same for `cpp`.
  Libraries, fresh tests, profiles, SQLite and reuse work as in the other languages.

## [0.0.8] - 2026-12-31

### Changed

- Commands use the whole machine. Two of them with two threads each ran at a time, now it is one for every
  two CPUs, up to 8, each with as many threads, but at least 2. `SANGULUM_BUILD_CPUS`
  [replaces the number of CPUs](docs/reuse.md#concurrent-requests).

## [0.0.7] - 2026-12-31

### Changed

- Blood builds and tests keep compiled objects between requests in a private `blood-cache/`
  directory of 1 GiB. After an edit only the affected modules
  [compile again](docs/reuse.md#build-reuse). The programs are the same bytes, and all tests still run.

## [0.0.6] - 2026-12-31

### Added

- `sangulum-lang add_input` declares a new file for one target if a host grants it. It picks the file list or
  the manifest that needs the entry and [prints the new text](docs/language/WORKFLOW.md#edit-a-manifest) as JSON.
- `sangulum-lang merge` judges branches that add inputs. Before, the first new file made the
  answer inconclusive.

## [0.0.5] - 2026-12-31

### Added

- `list "src/queue.files"` in `inputs` stands for every file that a [file list](docs/manifest.md#tests-and-file-lists)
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
- Blood and Go support [libraries and standalone test targets](docs/manifest.md#libraries-and-standalone-tests).
  A shared library gets one build action. A test target needs no executable.
- `verify` keeps versioned [planning snapshots](docs/reuse.md#incremental-planning).
  Use `--stats` to inspect invalidation, command counts and build hits.
- The optional field [`native`](docs/manifest.md#native-code) lists what a target uses from C.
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

- `blood-program` builds and tests [workspaces](docs/manifest.md#blood-workspaces) with several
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
  that have a target and skips [some directories](docs/manifest.md#excluded-files).
- The `sangulum-build` CLI and its self-build target are now `sangulum`.
  The development shell runs the Build CLI by name and selects the Engine
  through `SANGULUM_ENGINE`.
