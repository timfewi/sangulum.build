# <img src="docs/logo.svg" width="52" height="52" align="middle" alt=""> Sangulum Build

**Which targets does a change affect, and why?** Sangulum Build traces a
changed file through your dependency graph. For [Blood](https://github.com/anomalyco/blood)
projects, it also plans and runs builds and tests.

In the [Diamond example](fixtures/diamond), editing `src/parser.blood`
affects the parser and the compiler that depends on it. The formatter
stays unaffected.

**Pre-release.** You can explore the graph and plan builds without installing
Sangulum Engine. Use `verify` only with [trusted projects](SECURITY.md).

[CLI reference](docs/cli.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md)

## Quick start

On Linux x86-64-v3 with Nix flakes enabled, enter the development shell
at the repository root. It provides Blood 0.0.26 and Clang 23.1.7.

```sh
nix develop
export BLOOD_CC="$(command -v clang)"
mkdir -p build
blood --frozen build -o build/sangulum-build
build/sangulum-build affected --project fixtures/diamond --changed src/parser.blood
```

The command lists `compiler` and `parser`. To see why the compiler is affected,
ask for the dependency path.

```console
$ build/sangulum-build explain compiler --project fixtures/diamond --changed src/parser.blood
compiler is affected by changes to inputs of parser: src/parser.blood
path from the edit: parser, compiler
```

Run `build/sangulum-build plan compiler --project fixtures/diamond` to
inspect the build and test actions in order.

## Using your own project

Define targets, inputs and dependencies in
[`sangulum-build.json`](fixtures/diamond/sangulum-build.json) at the project root.
Run the CLI there or pass `--project DIR`. Add `--json` for machine-readable output.

| Command | What it does |
| --- | --- |
| `affected --changed PATH` | Lists targets affected by a change. |
| `explain TARGET --changed PATH` | Shows why a target is affected or independent. |
| `plan TARGET` | Lists build and test actions in order. |
| `engine` | Checks the [Sangulum Engine](https://github.com/timfewi/sangulum-engine) backend. |
| `verify TARGET` | Reuses verified builds when possible and runs every test afresh. |

Only `engine` and `verify` need the Engine. See the [CLI reference](docs/cli.md)
for the manifest format, [verification setup](docs/cli.md#verify) and JSON examples.
Add [`--keep-outputs NAME`](docs/cli.md#keeping-executables) to `verify`
to keep private, writable copies of the executables.

## Experimental language

The [language CLI](language/) converts `BUILD.sangulum` to a Build manifest
and checks how edits affect the declared graph. Try it from the repository
root in the same development shell.

```sh
cd language
just build
build/sangulum-lang lower < examples/build/BUILD.sangulum
```

## License

Sangulum Build uses [Apache 2.0](LICENSE). The bundled
[Blood skill](.agents/skills/blood/SKILL.md) comes from
[anomalyco/blood](https://github.com/anomalyco/blood/tree/v0.0.26/skills/blood)
under the [MIT license](.agents/skills/BLOOD-LICENSE.txt).
