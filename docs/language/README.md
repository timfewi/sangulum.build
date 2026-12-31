# The language and its checks

**Experimental.** `BUILD.sangulum` is the manifest of Sangulum Build. The
[CLI reference](../manifest.md) describes its syntax. This guide is about
`sangulum lang`, the commands that edit such a file safely and check what an edit
may affect. They are a program of their own, `sangulum-lang`. Its commands and the
certificate format may still change.

Can a coding agent change a build and demonstrate exactly which targets its edit
can affect, even after another agent changes the dependency graph?

## Start with a broken promise

An agent edits `src/formatter.blood`. Only the formatter depends on that file.
Another agent makes the parser depend on the formatter. Both changes fit
together without a cycle, yet the original edit now reaches the parser and
the compiler too. A clean merge can invalidate the first agent's promise.

| What you want to do | Where to start |
| --- | --- |
| Edit a manifest and replay a merge | [Workflow](WORKFLOW.md) |
| Reproduce the change by hand | [Diamond example](../../examples/diamond.json) and [walkthrough](PROOF.md#walkthrough) |
| Define exactly what an agent may promise | [Proof rules](PROOF.md) |
| Understand the checker and its certificate | [Implementation](IMPLEMENTATION.md) |
| See what is missing before a stable release | [Roadmap](ROADMAP.md) |
| Trace how other projects solve related problems | [Rattle, Blood, Bazel and Nix source guide](REFERENCES.md) |

## Try it

On Linux, enter the development shell with `nix develop` at the repository root. It puts `build/` on `PATH`.

```sh
just build
sangulum lang fmt < fixtures/diamond/BUILD.sangulum
sangulum lang impact fixtures/diamond/BUILD.sangulum < examples/policy.json
sangulum lang demo
```

`demo` checks the promise from above before and after the new dependency. Each
line labels a graph and gives its result.

```text
base {"verdict":"proved","affected":["formatter"],"path":[],"diagnostic":""}
candidate {"verdict":"refuted","affected":["compiler","formatter","parser"],"path":["formatter","parser"],"diagnostic":""}
```

The demo exits with 0 although it demonstrates a refutation. The example supplies
the change and the policy for illustration. A real caller must supply both
independently of the edit under review and accept only `proved`.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | The command succeeded. For `impact`, `merge` and `verify` the claim is proved. |
| 1 | The claim is refuted, the manifests that `diff` compares differ or `owners` found no owner. |
| 2 | The input is invalid, the claim is undecided, the call is wrong or `sangulum-lang` cannot start. |

`impact`, `merge` and `verify` print their report on stdout even if the claim is refuted
or undecided. A command that is refused prints nothing there, and its message on stderr
has the code of the error, such as `invalid_manifest`, `stale_base` or `not_granted`. Check
the exit code before you use the output: if stdout itself fails, for example on a full
disk, the program exits with 2 but may have written a part.

| Error code | Meaning |
| --- | --- |
| `usage` | The command or an operand is wrong or missing. |
| `invalid_input` | A file or stdin cannot be read, is too large or not UTF-8, or a path is not one that a manifest can name. |
| `invalid_manifest`, `missing_dependency`, `cycle`, `output_collision` | The manifest is wrong, as for [`plan`](../cli.md#errors-of-a-plan). |
| `unknown_target` | The manifest does not have the target. |
| `invalid_policy` | The grant, policy or list of obligations is malformed. |
| `not_granted` | The grant allows another edit than the requested one. |
| `stale_base` | The manifest is not the version that you named. Read it again and take its new `id`. |
| `input_conflict` | The target has the file already in the other role. |
| `inexact_inputs` | One input lies below another one, so the owner of an edit is not clear. |
| `invalid_claim` | The claim or its certificate is malformed or cannot be decided. |

## Replay a certificate

```sh
sangulum lang certificate | sangulum lang verify
```

Expect **exit 1** and a report with `"verdict":"refuted"` for the example. The record
matches, but the candidate breaks the promise. Exporting a record alone never grants
approval. A certificate has at most 1 MiB and counts only byte for byte, including the final newline.

Both commands use `examples/diamond.json` as their trusted example. Keep it
independent of the supplied record. For integration, pass trusted graphs, edit and
policy to [`verify_certificate`](../../src/proof/certificate.blood). The example does
not authenticate a caller or establish a real policy.

## What a verdict does not say

A graph certificate bounds the impact **within the declared graph**. Hidden reads,
runtime behavior and the correctness of a program need separate evidence. Sangulum
Build plans actions and reports the results of builds and tests, and Sangulum Engine
provides the workspaces for them.
