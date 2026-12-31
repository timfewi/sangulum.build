# Contributing to Sangulum Build

Start with the [diamond example](fixtures/diamond) and the
[CLI reference](docs/cli.md). Follow the [code of conduct](CODE_OF_CONDUCT.md).
Report suspected vulnerabilities [privately](SECURITY.md).

## Proposing a change

For a bug, include a minimal `BUILD.sangulum`, the exact command, expected and actual
output, exit code and tool versions. For a new rule or JSON schema change,
open an issue first with a concrete example and compatibility implications.

Keep pull requests focused. Write implementation and tests in Blood. Add a
regression test beside the affected module, update examples and explain any
change to ordering, exit codes or JSON fields. Keep generated files, private
paths and credentials out of commits.

## Source layout

Keep each `*_tests.blood` file beside the module it exercises.

- `src/cli/` handles arguments, output and exit codes.
- `src/language/` parses and formats `BUILD.sangulum`. It judges no value.
- `src/rules/` validates each rule and selects the inputs and commands of its actions.
- `src/planning/` reads manifests, builds the graph and explains affected targets.
- `src/incremental/` validates saved orderings, invalidates action computations and persists snapshots.
- `src/execution/` selects toolchains, runs actions in Engine workspaces and checks test reports.
- `src/cache/` fingerprints build actions and stores verified artifacts.
- `src/changes/` compares manifests, applies granted edits and replays promises on a merge.
- `src/proof/` checks impact claims and their certificates. It has no effects and
  shares no traversal with the planner.

`src/cli/main.blood` is the program `sangulum` and `src/cli/lang.blood` is
`sangulum-lang`, which `sangulum lang` starts. The help of each comes from a table of its commands,
in `src/cli/commands.blood` and `src/cli/lang.blood`.

The reference has a page for the [commands](docs/cli.md), the [manifest](docs/manifest.md) and
[reuse](docs/reuse.md). Change it together with the program. `just check` runs the examples in it and refuses
another overview than `sangulum --help`, output that differs, a manifest that is not formatted, a dead link and
a command, error code or variable that no page explains.

Add each new file to the [file list](docs/manifest.md#tests-and-file-lists) of its directory, such as
`src/planning/planning.files`, with `source` or `test` before it.
Only tests that start the Engine belong to no target. Give their files the suffix
`_engine_tests.blood` and list them in `excluded` of [`BUILD.sangulum`](BUILD.sangulum). `just check`
refuses a file that neither of them mentions. `just format` writes all of them in the standard layout.

## Local checks

Use Linux x86-64-v3 with Git. Run `nix develop` with flakes enabled or
install the tools in the [quick start](README.md#getting-started) and Just. This
command checks, lints and tests everything that works without Sangulum Engine:

```sh
just check
```

The development shell also has the [Sangulum Engine](https://github.com/timfewi/sangulum.engine)
at the revision in `flake.lock`, so `sangulum engine` works. Nix builds it once.
In a shell of your own, set the variables of the [verification setup](docs/cli.md#verify).
The Engine needs Git, `tar`, coreutils and `find` on your `PATH`. The workspace tests also use
`cmp` (from diffutils).

```sh
just build
```

The [build](tools/self_build.sh) starts with a program that Blood built. That
program verifies [`BUILD.sangulum`](BUILD.sangulum), and so does the result. Each run starts
without a cache and must execute every Blood test that needs no Engine. Both results must be
the same bytes and end up in `build/`. Run it after changes to the manifest, the rules or `verify`.

After changes to `flake.nix`, [`tools/check_package.sh`](tools/check_package.sh) builds the package that
people install and verifies all examples with it in an empty environment.

Run the full suite with fresh test verdicts. The tests create temporary state.
Limit parallel jobs to reduce contention between the integration tests,
which each start several compiler processes.

```sh
(umask 077 && BLOOD_JOBS=2 BLOOD_NO_VERDICT_CACHE=1 blood --frozen test)
```

The diamond tests compare Engine results with direct Blood builds after a
local parser edit. They check output hashes, compiler output and test counts
and verify that a failing parser test stops the compiler build.

The Go integration test uses the pinned Go SDK and a private state directory.
It checks executable reuse after a test-only edit, a source rebuild and the
effect of a failing Go test on a dependent Blood build. The Rust one does the same for the
[workspace fixture](fixtures/crates) and also edits a vendored package, and the Java one
edits a library, a resource and an archive. CI runs all
`*_engine_tests.blood` files after the self-build.

Include the checks you ran and any missing prerequisites in the pull request.
Run the full suite before releasing or merging changes to Engine integration.

## Changelog

Summarize user-visible changes under `Unreleased` in [CHANGELOG.md](CHANGELOG.md).
Group entries by Added, Changed, Deprecated, Removed, Fixed or Security as
needed. Omit empty groups and internal housekeeping.

For a release, move those entries under a heading such as
`## [0.1.0] - YYYY-MM-DD` and leave an empty `## Unreleased` above it.
Keep the entire file at or below 8,192 bytes. Remove the oldest complete
released sections first. Preserve unreleased changes and condense entries
if necessary. Git history retains older sections.
