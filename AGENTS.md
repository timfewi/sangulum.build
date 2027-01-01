# Contributing to Sangulum Build

Read README.md for the command line, manifest format and setup. Check
`git status --short`, `git diff` and `git diff --cached` before editing.
Preserve existing work and stage only the files you reviewed.

## Layout

One Blood package holds two programs, `sangulum` and `sangulum-lang`. The
[source layout](CONTRIBUTING.md#source-layout) says what each directory owns. Add new
files to the `*.files` list of their directory. Build uses `BUILD.sangulum` and these lists to
build itself. Keep the package and
`fixtures/diamond` on the same Blood release.

## Development

- For manifest edits, change analysis or verification, use the bundled
  [Sangulum skill](.agents/skills/sangulum/SKILL.md). If your agent does
  not discover skills automatically, open that file directly.
- Write implementation and tests in Blood. Before editing Blood files,
  read the bundled Blood skill or run `blood guide` and `blood guide std`.
- Use the compiler version in `package.blood`. Keep toolchain changes in
  sync with the archive hash in `flake.nix`, lockfiles and README.md.
- Keep the Engine integration behind its CLI and versioned JSON interface.
  Preserve deterministic ordering, exit codes and machine-readable errors.
  Update the README examples and add regression tests for behavior changes.
- Keep `docs/cli.md`, `docs/manifest.md` and `docs/reuse.md` up to date in the same change as the program.
  `tools/test_docs.py` runs their examples and finds what they do not explain, but it cannot judge the text.
- For a change of the language, cover a valid input, a refusal and the message
  that a caller needs to recover. The formatter must keep every comment.
- `src/proof/` must stay without effects and independent of the planner's
  traversal. For `impact`, `merge` and `verify` only exit code 0 allows a claim.
- Never execute model output. Collecting answers consumes quota and needs approval.
- Keep credentials, personal paths, local plans and generated state out of
  commits, fixtures and diagnostic examples. Use temporary directories for
  tests. Never run cleanup against a contributor's working directory.

## Verification

Work in `nix develop` on Linux. `just check` runs everything that needs no Engine,
as CI does. `just build` lets Sangulum Build build and test itself. Run it and the full
suite after changes to the manifest, a rule, the cache or `verify`.

```sh
just check
just build
(umask 077 && BLOOD_JOBS=2 BLOOD_NO_VERDICT_CACHE=1 blood --frozen test)
python3 -B tools/test_evidence.py
```

Report which checks passed, failed or could not run. Include the missing
prerequisite when a check is blocked.
