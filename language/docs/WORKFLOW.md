# Language workflow

## Edit a Build manifest

Enter `nix develop` at the repository root, then run `cd language` and `just build`.
Run the commands below from `language/`.

```sh
tool=build/sangulum-lang
source_file=examples/build/sangulum-build.json
base=$("$tool" id < "$source_file")
"$tool" add_dependency "$base" parser formatter examples/build/grant.json < "$source_file"
```

The host pins the original bytes with a BLAKE3 identifier and provides a
separate, trusted grant for one edge. The caller must control the grant
path and recheck the base before persisting a candidate. Never redirect
output over the input. The command writes only to stdout and returns 2
on refusal. Diagnostics identify the target and field when known. Offsets
are zero-based UTF-8 bytes with an exclusive end. Equal offsets mark a point.

An existing edge on the current base preserves every byte. A stale base
fails even for a no-op. Like [Blood's editor](REFERENCES.md#blood), the
operation validates the entire document, inserts only inside the selected
list and validates the rendered result. Unlike a generic Buildozer edit,
this operation requires an explicit expected base and a host grant.
The reader checks Build v1 structure, paths, output collisions and graph
invariants. Several targets may own the same exact input. An input
strictly above another input would narrow Build's overlap semantics under
exact matching, so the reader refuses that manifest. Actual files and symlink checks remain Sangulum Build's job.

## BUILD.sangulum

```sh
"$tool" fmt < examples/build/BUILD.sangulum
"$tool" lower < examples/build/BUILD.sangulum
"$tool" to-source < examples/build/sangulum-build.json
```

A document contains one or more `target NAME { ... }` declarations.
Write the six fields in order as in [the example](../examples/build/BUILD.sangulum).
Rule and entry use JSON strings. Inputs, tests and outputs use JSON string
arrays. The final `needs` list contains comma-separated bare target names.
Spacing is insignificant. This experiment omits comments, commands and
expressions. Use `fmt` for stable whitespace, `lower` for Build v1 JSON
and `to-source` for the reverse direction. Both readers validate all targets.
Declaration and list order survive formatting. The `graph` command projects
a JSON manifest to the reduced impact graph, including package inputs.

The four Blood programs in [the example project](../examples/build/package.blood)
let Sangulum Build plan and verify the full manifest. The reduced
[certificate example](../examples/diamond.json) is a different input.

## Replay two branches

```sh
"$tool" impact "$source_file" < examples/build/policy.json
"$tool" merge "$source_file" "$source_file" "$source_file" "$source_file" < examples/build/obligations.json
```

Replace the four manifest paths with the base, left, right and proposed
merge respectively. The host supplies two protected obligations on stdin,
left first. Use complete exact changed paths. The checker cannot discover
omissions in this input. Both commands exit 0 for proved, 1 for refuted
and 2 for invalid or unknown. A malformed snapshot fails before replay.
A merged cycle invalidates the acyclicity condition for both obligations.
The report shows one cycle in target-to-dependency order, marking every
edge absent from the base as added. No impact checks run on a cyclic graph.

Each branch may add or remove dependencies. The merged edge set must keep
base edges present on both sides and include every new edge. A cycle,
conflicting rule declarations or two edits to the same file block the
merge. Target membership changes, input ownership changes and unsupported
rule edits are inconclusive. The checker evaluates both obligations on the
base, respective branch and merged graph. The report lists additions on
the merged witness and removals on the base witness. The fields
`branch_added` and `branch_removed` give the same comparison between
each branch and the base, even when the merged claim holds. Removing a dependency
cannot hide a violation in the base. As with [Rattle](REFERENCES.md#rattle),
ordering can invalidate an assumption. These checks cover declarations,
not the timing of actual file reads.

## Review and execute a trusted plan

Use only a trusted, quiescent checkout with a commit and trusted tools.
Build [the planner](../../README.md#quick-start) at the repository root.
Run `just build` in `language/`. Both programs use the same Blood 0.0.26
shell, which sets `BLOOD_CC` and `SANGULUM_BLOOD_V1_PATH`. Point
`SANGULUM_ENGINE` at the absolute path of a trusted Engine executable.
Use a private state directory outside the checkout.

```sh
export SANGULUM_BUILD="$(realpath ../build/sangulum-build)"
export SANGULUM_ENGINE="${SANGULUM_ENGINE:?Set the absolute Engine path}"
SANGULUM_BUILD_HOME="$(mktemp -d)"
export SANGULUM_BUILD_HOME
python3 -B tools/test_evidence.py -v
python3 tools/evidence.py review examples/build core > "${SANGULUM_BUILD_HOME:?}/review.json"
cat "${SANGULUM_BUILD_HOME:?}/review.json"
```

Check the exact commands, paths, input hashes, environment and toolchain.
After approving the record, pass it through a host-controlled channel.

```sh
python3 tools/evidence.py execute examples/build core < "${SANGULUM_BUILD_HOME:?}/review.json"
```

The adapter re-plans before invoking Build v1 verify, compares the action
list with the approved plan, checks fresh test counts and hashes each
reported object under `$SANGULUM_BUILD_HOME/objects`. It trusts Build to
associate output paths with digests. Missing or evicted objects prevent
verification. A digest mismatch gives `invalid_artifacts`. The adapter
rechecks the snapshot after execution. It records the selected tool
paths and executable hashes, not every transitive system dependency. Build
reports its own cache decisions. A reused build still needs fresh tests.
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
[driver](../tools/benchmark.py) checks fixture, prompt and answer hashes
and rescores [all attempts](../benchmarks/diamond.json). Replay uses
the [original package declaration](../benchmarks/diamond-package.txt)
from the Blood 0.0.25 measurements. Its recorded digest is unchanged.
New runs use the current example on Blood 0.0.26. Each model had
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
inside a declaration. The wording may contribute. Keep the grant-bound JSON
edit for its explicit stale-base and authorization checks. This single task
cannot establish a general model ranking or a benefit from new syntax.

Generation time covers the whole OpenCode process. The summary adds the
separately measured edit and check time for that format and round to each
successful turn. The estimated median was 6.834 s and the maximum 32.536 s
over 15 successes. Unsuccessful turns remain in the denominator of the success
rate and in the token cost. Tokens sum reported input, output, reasoning
and cache reads and writes across attempts per success. Tokenizers differ.
The two rounds do not establish cold and warm inference latency.

JSON replacement runs in Python. Typed editing and lowering launch the CLI.
All three use the same post-edit check, including merge replay, a clean
impact check and two Build affected queries. Base identity setup precedes
timing. Bazel uses equivalent filegroup edges and two batch `rdeps` queries,
including JVM startup. It supplies a closure comparison only. There are no
equivalent Blood actions in that baseline. For the common edited Blood graph
we measured approved execution separately. The first run took 45.34 s and
the repeat took 18.10 s. Build reused four artifacts and reran all four tests.
These local measurements overlapped with integration tests and other
workloads. Treat elapsed times as observations under load.

### Repeat locally

Use the trusted setup above, Python 3.11 or newer and a fresh work directory.
For timings, set `BAZEL` and `BUILDOZER` to absolute paths, `JAVA_HOME` to
JDK 21 and `BAZEL_EXTERNAL` to the prepared offline repository cache with
`rules_cc+`, `rules_java+`, `rules_python+`, `bazel_skylib+`, `bazel_features+`
and `protobuf+`. Version labels and binary hashes accompany the measurements.

```sh
export LANG_BIN="$(realpath build/sangulum-lang)"
work="$(mktemp -d)"
python3 -B tools/benchmark.py timings "${work:?}"
python3 -B tools/benchmark.py execution "${work:?}"
```

To collect a new sample with authorized OpenCode accounts, use a separate
empty directory outside the checkout. The command
`python3 -B tools/benchmark.py collect DIRECTORY --confirm-24` makes up to
24 quota-consuming requests. Each reserved slot is skipped on restart.
Review the resulting JSON for unexpected content before sharing.
