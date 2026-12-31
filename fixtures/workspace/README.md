# Workspace fixture

A Blood workspace with three packages. The program `app` depends on both others:

| Member | Purpose |
| --- | --- |
| `app` | Prints the initials of its first argument as ASCII codes in upper case, one per line |
| `words` | A library with tests and without native code |
| `letters` | A binding to `toupper` of the C library |

[`BUILD.sangulum`](BUILD.sangulum) declares one target with the files of all members. The
[CLI reference](../../docs/manifest.md#blood-workspaces) explains why. These are its commands,
run in this directory:

```sh
blood --frozen build app.main --release -o build/initials
blood --frozen test words/src/words_tests.blood
build/initials 'build system'
```

The tests of `verify` use `letters` as a Git submodule.
