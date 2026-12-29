# Working on Sangulum Language

Read [README.md](README.md), [ROADMAP.md](ROADMAP.md) and the
[source guide](docs/REFERENCES.md) before editing. Inspect the working tree
and index. Preserve other contributors' changes.

## Development

Use Linux on x86-64 or ARM64. Run `nix develop` from the repository root.
Run the commands below from `language/` so the CLI can find the examples.

- `just start` runs the Diamond demo. Its successful run includes a refutation.
- `just test` runs the Blood suite. Use `just test -k Diamond` for a subset.
- `just build` produces `build/sangulum-lang`. Rebuild before testing the CLI.
- `just check` checks, lints and tests Blood in a fresh clone. With a local
  Checkflow configuration it runs the fast profile defined there.
- `just ci` runs the [Language checks](../.github/workflows/ci.yml) inside the shell.
  It includes formatting, Blood checks, a native build, CLI tests and offline
  replay of the recorded benchmark. CI also evaluates the shared flake from the repository root with
  `nix flake check --all-systems --no-update-lock-file`.

Before changing Blood code, consult the matching Blood skill or run
`blood guide` and `blood guide std`. Keep both packages and their examples aligned with
the release and both Linux hashes in [the shared flake](../flake.nix).
Review lock changes and check Build's [cache recipe](../src/cache/reuse.blood).
Preserve the original benchmark inputs and recorded versions.

## What to verify

Keep tests beside the implementation in `src/`. Add command-level regressions
to [tools/test_cli.py](tools/test_cli.py). For a language change, cover one
valid input, one refusal and the diagnostic a caller needs to recover.

- `src/language/` reads Build v1 and formats `BUILD.sangulum`. Check round
  trips and preserve target order.
- `src/graph/` computes impact in the declared graph. Check the smallest
  violating path against the independent reference tests.
- `src/changes/` applies typed edits and replays merge obligations. Test
  stale inputs, denied grants and newly reachable targets.
- `src/proof/` verifies certificates against independently trusted inputs.
  Check exact bytes, including the final newline. Follow the
  [checker contract](docs/IMPLEMENTATION.md#checker-contract).
- `src/cli/` owns command dispatch and exit codes. For verification, impact
  and merge, only 0 allows a claim. A refutation exits 1. Invalid or
  inconclusive input exits 2.

Keep execution evidence separate from graph claims. Follow the
[workflow](docs/WORKFLOW.md) for optional integration tests with trusted
Sangulum Build and Engine binaries. Never execute model output. Remote
benchmark collection requires explicit approval and consumes quota.

## Before handoff

Run targeted tests and `just check` once. When committing with the local
Checkflow hook, let the hook run the fast profile instead. Run `just ci`
for changes to the CLI, shared shell, workflow or benchmark. Report any
checks that failed or could not run.

Keep shared setup in the README and behavior in `docs/`. Keep `CLAUDE.md`
as an import of this file. Keep personal `devenv.*`, hooks, local guides,
credentials and generated outputs out of Git. The public commands must work
without local tooling or external services after shell setup.
