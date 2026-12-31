# Language workflow

Enter the development shell with `nix develop` and run `just build`. All commands
below start at the repository root.

## Edit a manifest

```sh
manifest=fixtures/diamond/BUILD.sangulum
base=$(sangulum lang id "$manifest")
sangulum lang add_dependency "$manifest" "$base" parser formatter examples/grant.json
```

The host pins the original bytes of the manifest and of every
[file list](../manifest.md#tests-and-file-lists) that it names with one BLAKE3 identifier and provides a
separate, trusted [grant](../../examples/grant.json) for one edge. The caller must
control the grant path and recheck the base before persisting a candidate. Never
redirect output over the input. The command prints the new manifest, as an edge changes no list. It
writes only to stdout and exits with 2
on refusal. A fault in the text of the manifest is reported with its line and column and,
inside of a target or field, with their names.

An existing edge on the current base preserves every byte. A stale base
fails even then. Like [Blood's editor](REFERENCES.md#blood), the
operation validates the entire document, inserts only inside the selected
list and validates the result. Unlike a generic Buildozer edit,
this operation requires an explicit expected base and a host grant.

A new file is added in the same way. The [grant](../../examples/grant_input.json) names
the target, the path and the role `source` or `test`.

```sh
sangulum lang add_input "$manifest" "$base" parser test src/parser_tests.blood examples/grant_input.json
```

The operation chooses the place, so nobody has to know how a project splits its lists. The entry
goes into the nearest file list at or above the directory of the new file that only this target
names. If there is none, it goes into the manifest itself, because an entry in a shared list would
change targets that the grant does not mention. There it stands behind the last file that sorts
before it, wherever the entries for lists are. Comments, line ends and the order of the other
entries stay. A manifest in the standard layout is formatted again, which can break a line that has
become too long. Any other layout stays as it is. The answer is one JSON object:

| Key | Content |
| --- | --- |
| `schema_version`, `operation` | 1 and `add_input` |
| `changed` | `false` if the target has the file in this role already |
| `file` | the manifest or the list that declares the file, relative to the project |
| `text` | the whole new text of `file` |
| `id` | the identity of the manifest and its lists once `text` is written |

An input that has the other role already is refused with `input_conflict`, since dropping a test needs
a decision by a person. Whether the file exists is left to `plan`.

The manifest is checked by the same code as for `plan`, including paths, output
collisions and cycles. Several targets may own the same exact input. An input
strictly above another one would let an edit of the lower file miss the owner
of the upper one, so these operations refuse such a manifest with `inexact_inputs`.
Only `plan` and `verify` look at the files themselves and refuse
[undeclared sources](../manifest.md#excluded-files).

## Format a manifest

```sh
sangulum lang fmt < "$manifest"
sangulum lang fmt < src/planning/planning.files
sangulum lang graph "$manifest"
```

`fmt` prints the standard layout. Fields follow the order of the
[CLI reference](../manifest.md). Targets, `excluded`, list entries and comments keep theirs.
The entries of a field stand on one line if it fits into 100 bytes and has no comment, otherwise
each has its own. `fmt` tells a file list by its first word and puts each entry on a line. It never
looks at other files. `graph` prints names, inputs and dependencies as JSON. It counts a file list as an
input of every target that names it, and so do all checks of a claim: an edit of a list affects these targets.

## Compare two manifests

```sh
old=$(mktemp -d)
git archive HEAD | tar -x -C "$old"
sangulum lang diff "$old/BUILD.sangulum" BUILD.sangulum
sangulum lang owners "$old/BUILD.sangulum" src/planning/graph_tests.blood
```

A manifest is read with the file lists beside it, so an old version needs the old lists.
`diff` shows which declarations differ and ignores layout, comments and the order of entries.
It knows every field of a target and `excluded`. A file that moves between the manifest and a list is
no difference. `tests` stands for the inputs with the word `test`.

```text
changed target compiler
  - inputs src/parser_tests.blood
  + inputs src/syntax_tests.blood
  - tests src/parser_tests.blood
no target runs src/syntax_tests.blood
```

A moved file is one removed and one added entry, because names alone do not prove a move. The
last lines name inputs that look like a test but that no target selects, unless the old
manifest had the same gap. Such a file never runs, which can be intended.

`owners` names the targets that declare exactly this path, its role (`input`, `test`, `output` or `list`) and
every place that has to change if the file moves, in the manifest or in a list. If an entry of `excluded`
covers the path, it names that entry. For a deleted file, ask the manifest from before the deletion.

With `--json` as the last operand both print one JSON object with `schema_version` 1. `diff` exits with 0 if
the manifests declare the same and with 1 if they differ. `owners` exits with 1 if no target declares the
path. A manifest with a fault in its text or its graph is an error in both, never an empty answer. Neither
looks at the files themselves, so only `plan` finds a missing or undeclared one.

## Replay two branches

```sh
sangulum lang impact "$manifest" < examples/policy.json
sangulum lang merge "$manifest" "$manifest" "$manifest" "$manifest" < examples/obligations.json
```

Replace the four manifest paths with the base, left, right and proposed
merge respectively. Each is read with the file lists of its own directory. The host supplies two protected obligations on stdin,
left first. Use complete exact changed paths. The checker cannot discover
omissions in this input. Both commands exit 0 for proved, 1 for refuted
and 2 for invalid or unknown. A malformed snapshot fails before replay.
A merged cycle invalidates the acyclicity condition for both obligations.
The report shows one cycle in target-to-dependency order, marking every
edge absent from the base as added. No impact checks run on a cyclic graph.

Each branch may add or remove dependencies. The merged edge set must keep
base edges present on both sides and include every new edge. A cycle,
conflicting rule declarations or two edits to the same file block the merge.
Each branch may also add inputs, as sources or tests. Its obligation must
list them among the changed paths, and the merge must have exactly the
inputs and tests of both sides. A file that only this branch brings in has
no owner in the base, so the check of the base leaves it out. If the merge
also uses the file as a list, all targets that name the list count. A
removed input, another role of an existing one, a change of target
membership and unsupported rule edits are inconclusive. It makes no
difference whether an input stands in the manifest or in a list, but a claim
about a list is inconclusive if the merge no longer names it. The checker
evaluates both obligations on the base, respective branch and merged graph.
The report lists additions on the merged witness and removals on the base
witness. The fields `branch_added` and `branch_removed` give the same
comparison between each branch and the base, even when the merged claim
holds. Removing a dependency cannot hide a violation in the base. As with
[Rattle](REFERENCES.md#rattle), ordering can invalidate an assumption. These
checks cover declarations, not the timing of actual file reads.

## Review and execute a trusted plan

Use only a trusted, quiescent checkout with a commit and trusted tools.
Set up the [environment for `verify`](../cli.md#verify) with a private state
directory outside the checkout.

```sh
python3 -B tools/test_evidence.py -v
export SANGULUM_BUILD="$PWD/build/sangulum"
python3 tools/evidence.py review fixtures/diamond core > "${SANGULUM_BUILD_HOME:?}/review.json"
cat "${SANGULUM_BUILD_HOME:?}/review.json"
```

Check the exact commands, paths, input hashes, environment and toolchain.
After approving the record, pass it through a host-controlled channel.

```sh
python3 tools/evidence.py execute fixtures/diamond core < "${SANGULUM_BUILD_HOME:?}/review.json"
```

The adapter plans again before invoking `verify`, compares the action
list with the approved plan, checks fresh test counts and hashes each
reported object under `$SANGULUM_BUILD_HOME/objects`. It trusts Build to
associate output paths with digests. Missing or evicted objects prevent
verification. A digest mismatch gives `invalid_artifacts`. The adapter
rechecks the snapshot after execution. It records paths and hashes for
the tools that the plan can use. For Go with C and SQLite these include the C compiler,
the optional cache driver, `setpriv`, the SQLite header and shared library.
A run need not use all of them. Build leaves out `setpriv` if another tool can change.
The hashes are recorded anyway, so a change to any of them needs a new approval.
Transitive system dependencies are outside the snapshot. Build reports its
own cache decisions. A reused build still needs fresh tests.
A nonzero exit never certifies success. A missing record supplies no
evidence. The integration suite injects a missing record, changed tool hash
and missing fresh counts, and runs an actual failing test in a disposable
copy. That expected failure appears on stderr.

Keep the approval private. Its digest detects accidental changes but does
not sign it. This adapter cannot prevent concurrent writes between checks.
Use an immutable checkout for enforcement. A directory backend provides
no network or process isolation. A graph verdict and execution results
are separate evidence and neither authorizes executing untrusted code.

## Diamond comparison

Run `python3 -B tools/benchmark.py summary` offline. The
[driver](../../tools/benchmark.py) checks fixture, prompt and answer hashes
and rescores [all attempts](../../benchmarks/diamond.json). The pilot ran on Blood
0.0.25 while Sangulum Build still read a JSON manifest. Its
[files](../../benchmarks/recorded) are kept byte for byte. Each model had
one turn per format in each of two rounds, a 90-second limit per turn,
no tools and no retries. OpenCode used fresh sessions and provider defaults.
Only the format instruction varied. The first call served as the pilot
and counts in the total. Model IDs identify routes. Server versions,
hidden prompts and provider cache state were outside our control.

A success requires the exact edit, the shortest path `formatter parser`
and a correct acceptance for the parser change. We compare text against
fixed answers. The driver applies only known operations to trusted fixtures.
It never executes model output.

| Model                    | Exact edits | Full successes | False approvals | False refusals |
| ------------------------ | ----------- | -------------- | --------------- | -------------- |
| DeepSeek V4.1 Flash Fast | 6/8         | 6/8            | 0               | 0              |
| GPT-6 Luna               | 6/8         | 1/8            | 5               | 0              |
| GPT-6.2 Sol              | 8/8         | 8/8            | 0               | 0              |

All five false approvals were Luna predictions on the same expanded graph.
They occurred twice with JSON and once each with typed edits, source and
Buildozer. One coincided with an invalid source edit. Another Luna reply
correctly predicted a conflict but included `core` in the path. That hop
runs against consumer order. In the six separate JSON, typed and source replays,
the checker rejected the expanded claim on the reference candidate and
accepted the clean control. Build and Bazel both found
`formatter`, `parser` and `compiler` for the first owner and only
`parser` and `compiler` for the second.

Full successes were 4/6 each for JSON and typed edits, 2/6 for source and
5/6 for Buildozer. All four source mistakes added `parser` before `needs`
inside a declaration. The wording may contribute. The typed edit exists
for its explicit stale-base and authorization checks. This single task
cannot establish a general model ranking or a benefit from new syntax.

Generation time covers the whole OpenCode process. The summary adds the
separately measured edit and check time for that format and round to each
successful turn. The estimated median was 6.834 s and the maximum 32.536 s
over 15 successes. Unsuccessful turns remain in the denominator of the success
rate and in the token cost. Tokens sum reported input, output, reasoning
and cache reads and writes across attempts per success. Tokenizers differ.
The two rounds do not establish cold and warm inference latency.

JSON replacement ran in Python. Typed editing and lowering launched the CLI.
All three used the same post-edit check, including merge replay, a clean
impact check and two Build affected queries. Base identity setup precedes
timing. Bazel uses equivalent filegroup edges and two batch `rdeps` queries,
including JVM startup. It supplies a closure comparison only. There are no
equivalent Blood actions in that baseline. For the common edited Blood graph
we measured approved execution separately. The first run took 45.34 s and
the repeat took 18.10 s. Build reused four artifacts and reran all four tests.
These local measurements overlapped with integration tests and other
workloads. Treat elapsed times as observations under load.

### Repeat locally

The harness for the timings lowered the language to JSON and is part of commit
`7ccd070`. To collect new answers with authorized OpenCode accounts, use an
empty directory outside the checkout. The command
`python3 -B tools/benchmark.py collect DIRECTORY --confirm-24` makes up to
24 quota-consuming requests. Each reserved slot is skipped on restart.
Review the resulting JSON for unexpected content before sharing.
