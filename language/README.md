# Sangulum Language

**Experimental.** The syntax and certificate format may change. See the
[roadmap](ROADMAP.md) for the scope of the prototype and open questions.

Can a coding agent change a build and demonstrate exactly which targets
its edit can affect, even after another agent changes the dependency graph?

The [Blood checker](src/graph/impact.blood) computes the impact of source edits
on a declared graph. The [demo](src/cli/main.blood) checks the same promise
before and after a dependency change. The [version 1 certificate](docs/IMPLEMENTATION.md#version-1-certificate)
records both results for independent replay. The [workflow](docs/WORKFLOW.md) also supports
typed JSON edits, experimental `BUILD.sangulum` files, two-branch replay
and separate execution evidence.

## Start with a broken promise

An agent edits `src/formatter.blood`. Only the formatter depends on that file.
Another agent makes the parser depend on the formatter. Both changes fit
together without a cycle, yet the original edit now reaches the parser and
the compiler too. A clean merge can invalidate the first agent's promise.

| What you want to do                             | Where to start                                                                        |
| ----------------------------------------------- | ------------------------------------------------------------------------------------- |
| Reproduce the change by hand                    | [Diamond example](examples/diamond.json) and [walkthrough](docs/PROOF.md#walkthrough) |
| Define exactly what an agent may promise        | [Proposed language and proof rules](docs/PROOF.md)                                    |
| Pick the next implementation task               | [Roadmap](ROADMAP.md)                                                                 |
| Trace how other projects solve related problems | [Rattle, Blood, Bazel and Nix source guide](docs/REFERENCES.md)                       |

## Division of work

Sangulum Language describes targets, typed edits and obligations.
Sangulum Build plans actions and reports the results of builds and tests.
Sangulum Engine provides execution workspaces. The first experiment
uses only graph data and requires neither a model nor an execution backend.

A graph certificate can establish a bound on impact **within the declared
graph**. Hidden reads, runtime behavior and the correctness of a program
require separate evidence.

## Run the experiment

On x86-64 or ARM64 Linux, use Nix with flakes enabled. From the repository
root, enter the [development shell](../flake.nix) for Blood 0.0.26, Clang,
Just, Python and Biome.

```sh
nix develop
cd language
just start
just test -k Diamond
just check
```

In a fresh checkout, `just check` checks, lints and tests the package.
If `.githooks/checks/config.json` exists, the recipe delegates all checks
to `checkflow fast`. That local profile determines which checks run and
requires Checkflow on PATH. The shared shell needs no local profile.

Run `just ci` for the [CI checks](../.github/workflows/ci.yml), including a
native build, end-to-end CLI tests and offline replay of the recorded
comparison. These checks need no API keys or sibling repositories.

`just start` reads `examples/diamond.json` and applies the example edit
in memory. `just build` produces `build/sangulum-lang`. Run it from
`language/`. Each output line labels a graph and gives its result.

```text
base {"verdict":"proved","affected":["formatter"],"path":[],"diagnostic":""}
candidate {"verdict":"refuted","affected":["compiler","formatter","parser"],"path":["formatter","parser"],"diagnostic":""}
```

A successful demo exits zero even when it demonstrates a refutation.
The fixture supplies both changes and policy for illustration. A real
caller must supply both independently of the edit under review and
accept only `proved`.

## Replay a certificate

Build once and run the two commands as separate processes from `language/`.

```sh
just build
build/sangulum-lang certificate | build/sangulum-lang verify
```

Expect **exit 1** for Diamond. The record matches but the candidate
breaks the promise. The verifier exits 0 only for a matching `proved`
result and 2 for a mismatch, unknown result or input error. Exporting a
record alone never grants approval. The CLI accepts at most 1 MiB and
requires the exact bytes including the final newline.

Both commands use the local Diamond fixture as their trusted example.
Keep it independent of the supplied record. For integration, pass
trusted graphs, edit and policy to [verify_certificate](src/proof/certificate.blood).
The example does not authenticate a caller or establish a real policy.

Read [the implementation study](docs/IMPLEMENTATION.md) for what to reuse
from Sangulum Build and which assumptions to test against Rattle, Bazel
and Blood.

## Try the language

```sh
just build
build/sangulum-lang lower < examples/build/BUILD.sangulum
build/sangulum-lang impact examples/build/sangulum-build.json < examples/build/policy.json
python3 -B tools/benchmark.py summary
```

The summary checks the [recorded trials](benchmarks/diamond.json) offline.
See [how to reproduce the measurements](docs/WORKFLOW.md#diamond-comparison)
for the optional external tools and the limits of the sample.

## Source layout

The Blood files share the `sangulum_lang` namespace. Tests live beside
the code they exercise. For example, `just test src/changes/merge.blood`
runs the merge tests.

- [cli](src/cli/) handles command dispatch, input and exit codes.
- [language](src/language/) reads Build manifests and formats `BUILD.sangulum`.
- [graph](src/graph/) validates dependencies and computes impact paths.
- [changes](src/changes/) applies typed edits and checks merge obligations.
- [proof](src/proof/) issues, verifies and benchmarks certificates.

## For the first contributor

Start with the [checker contract](docs/IMPLEMENTATION.md#checker-contract) and [roadmap](ROADMAP.md).
Keep the example independent of a particular parser. When proposing a new
language feature, give a valid change, a failing change and the smallest
diagnostic that lets an agent fix the failure.

## License

[Apache License 2.0](../LICENSE)
