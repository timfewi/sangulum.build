# Contributing to Sangulum Build

Start with the [diamond example](fixtures/diamond) and the
[CLI reference](docs/cli.md). Follow the [code of conduct](CODE_OF_CONDUCT.md).
Report suspected vulnerabilities [privately](SECURITY.md).

## Proposing a change

For a bug, include a minimal manifest, the exact command, expected and actual
output, exit code and tool versions. For a new rule or JSON schema change,
open an issue first with a concrete example and compatibility implications.

Keep pull requests focused. Write implementation and tests in Blood. Add a
regression test beside the affected module, update examples and explain any
change to ordering, exit codes or JSON fields. Keep generated files, private
paths and credentials out of commits.

## Source layout

Keep each `*_tests.blood` file beside the module it exercises.

- `src/cli/` handles arguments, output and exit codes.
- `src/planning/` reads manifests, builds the graph and explains affected targets.
- `src/execution/` runs and verifies actions in Engine workspaces.
- `src/cache/` fingerprints build actions and stores verified artifacts.
- [`language/`](language/) contains the experimental language and its verifier.
  Run `(cd language && just ci)` in the same development shell for its tests.

## Local checks

Use Linux x86-64-v3 with Git. Run `nix develop` with flakes enabled or
install the tools in the [quick start](README.md#quick-start). From the
repository root, these checks work without Sangulum Engine in Bash.

```bash
export BLOOD_CC="$(command -v clang)"
blood --frozen check
blood --frozen lint
(umask 077 && BLOOD_NO_VERDICT_CACHE=1 blood --frozen test \
  src/planning/*_tests.blood src/execution/engine_tests.blood src/cache/*_tests.blood)
mkdir -p build
blood --frozen build -o build/sangulum-build
build/sangulum-build plan compiler --project fixtures/diamond
```

For the full suite, install [Sangulum Engine](https://github.com/timfewi/sangulum-engine).
The Engine needs Git and `tar` on your `PATH`. The workspace tests also use
GNU `find` and `cmp` (from diffutils). Set `SANGULUM_ENGINE` and
`SANGULUM_BLOOD_V1_PATH` as described in the [verification setup](docs/cli.md#verify).
Run the suite with fresh test verdicts. The tests create temporary state.
Limit parallel jobs to reduce contention between the integration tests,
which each start several compiler processes.

```sh
(umask 077 && BLOOD_JOBS=2 BLOOD_NO_VERDICT_CACHE=1 blood --frozen test)
```

The diamond tests compare Engine results with direct Blood builds after a
local parser edit. They check output hashes, compiler output and test counts
and verify that a failing parser test stops the compiler build.

Include the checks you ran and any missing prerequisites in the pull request.
Run the full suite before releasing or merging changes to Engine integration.

To check that lowering the language example preserves all four Build plans,
build both CLIs and run the cross-package test from the repository root.

```sh
export SANGULUM_BUILD="$PWD/build/sangulum-build"
(cd language && python3 -B tools/test_evidence.py Workflow.test_plans_and_replay)
```

## Changelog

Summarize user-visible changes under `Unreleased` in [CHANGELOG.md](CHANGELOG.md).
Group entries by Added, Changed, Deprecated, Removed, Fixed or Security as
needed. Omit empty groups and internal housekeeping.

For a release, move those entries under a heading such as
`## [0.1.0] - YYYY-MM-DD` and leave an empty `## Unreleased` above it.
Keep the entire file at or below 8,192 bytes. Remove the oldest complete
released sections first. Preserve unreleased changes and condense entries
if necessary. Git history retains older sections.
