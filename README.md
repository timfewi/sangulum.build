# <img src="docs/logo.svg" width="52" height="52" align="middle" alt=""> Sangulum Build

Sangulum Build is a build and test tool for [Blood](https://github.com/anomalyco/blood)
projects. It reads [`BUILD.sangulum`](fixtures/diamond/BUILD.sangulum) to show
which targets a file change affects, explain why, and plan or run their builds and tests.

> [!WARNING]
> **0.0.1 is still in development and has not reached alpha.**
> The manifest format and CLI may change. Use `verify` only with
> [trusted projects](SECURITY.md).

## Try it

On x86-64-v3 Linux with Nix flakes enabled, run these commands from the repository root.
The shell provides Blood 0.0.26, Clang 23.1.7 and [Sangulum Engine](https://github.com/timfewi/sangulum.engine).

```sh
nix develop
just build
build/sangulum-build explain compiler --project fixtures/diamond --changed src/parser.blood
```

The compiler depends on the parser, so editing the parser affects both.

```text
compiler is affected by changes to inputs of parser: src/parser.blood
path from the edit: parser, compiler
```

Use `affected` to list all affected targets, `plan` to preview the steps and
`verify` to build and test a target. Only `verify` and `engine` require Sangulum Engine.

[CLI and manifest](docs/cli.md) · [Formatting and checking edits](docs/language/README.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md)

## License

Copyright 2026 Tim Witter

Licensed under the [Apache License, Version 2.0](LICENSE). See [NOTICE](NOTICE)
for attributions. The bundled
[Blood skill](.agents/skills/blood/SKILL.md) comes from
[anomalyco/blood](https://github.com/anomalyco/blood/tree/v0.0.26/skills/blood)
under the [MIT license](.agents/skills/BLOOD-LICENSE.txt).
