# Contributing to Sangulum Build

Read README.md for the command line, manifest format and setup. Check
`git status --short`, `git diff` and `git diff --cached` before editing.
Preserve existing work and stage only the files you reviewed.

## Packages

Build lives at the repository root. Read [the Language guide](language/AGENTS.md)
before working in `language/`. Use the shared `nix develop` shell from the root.
Keep both packages and their examples on the same Blood release.

## Development

- Write implementation and tests in Blood. Before editing Blood files,
  read the bundled Blood skill or run `blood guide` and `blood guide std`.
- Use the compiler version in `package.blood`. Keep toolchain changes in
  sync with the archive hash in `flake.nix`, lockfiles and README.md.
- Keep the Engine integration behind its CLI and versioned JSON interface.
  Preserve deterministic ordering, exit codes and machine-readable errors.
  Update the README examples and add regression tests for behavior changes.
- Keep credentials, personal paths, local plans and generated state out of
  commits, fixtures and diagnostic examples. Use temporary directories for
  tests. Never run cleanup against a contributor's working directory.

## Verification

Run these commands from the repository root on Linux with Blood and Git on
PATH. Set `BLOOD_CC` to the absolute path of Clang. For workspace tests,
include `tar`, GNU `find` and `cmp` on the host PATH. Set
`SANGULUM_ENGINE` to the absolute path of the Engine executable and
`SANGULUM_BLOOD_V1_PATH` to a colon-separated list of absolute tool
directories containing Blood, Clang, Bash, Git and standard Unix utilities.

```sh
blood --frozen check
blood --frozen lint
(umask 077 && BLOOD_JOBS=2 BLOOD_NO_VERDICT_CACHE=1 blood --frozen test)
```

For changes to the executable, also build and exercise the diamond fixture.

```sh
mkdir -p build
blood --frozen build -o build/sangulum-build
build/sangulum-build plan compiler --project fixtures/diamond
```

Report which checks passed, failed or could not run. Include the missing
prerequisite when a check is blocked.
