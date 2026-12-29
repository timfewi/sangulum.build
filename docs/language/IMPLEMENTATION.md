# From a declared graph to an impact verdict

Start with one question. Does the original impact bound still hold after
a dependency is added? Keep the graph, changed paths and protected bound
as separate arguments. The first implementation can answer this question
without a new grammar, an action cache or an execution engine.

Run `just test src/proof/diamond_tests.blood` in the development shell. The
[reference test](../../src/proof/diamond_tests.blood) reads the [fixture](../../examples/diamond.json)
and enumerates paths from each target back through its dependencies.
It builds the explanation in the other direction as it returns. Only the
test compares results with `expected`. Enumeration can be exponential and
assumes a tiny, valid DAG with known owners. Keep it out of production.

## What to reuse

**The planner already answers part of the question.** See `src/planning/`.
`graph.resolve` checks the whole graph. In `affected.blood`, `select`
returns direct owners, affected targets and undeclared paths. In
`explain.blood`, `find_path` computes a shortest explanation for a
specific target. The checker stays a separate implementation, so that each can be tested
against the other. Two differences matter.

- Build's `touches` includes ancestors and descendants. For a declaration
  of `src/parser.blood`, a change to `src` can select the parser in Build.
  S0 only knows exact files. Without a declaration for `src` it must return
  `unknown`. Never silently narrow Build's selection.
- Build's Diamond manifest also declares rules, tests, outputs and package files.
  The reduced fixture has only names, source files and edges. The [manifest reader](../../src/planning/manifest.blood)
  preserves every owner of `package.lock` and rejects duplicate names. The fixture cannot stand in for a build plan.

## Three implementation decisions

### Bazel supplies a comparison for reachability

[Bazel query](https://bazel.build/query/language#rdeps) computes reverse
dependencies within a universe. If we used the allowed targets as that
universe, the very edge we need to detect could disappear. In Diamond,
start at formatter and search the **whole candidate**. Apply the bound
only to the result. [somepath](https://bazel.build/query/language#somepath)
may return an arbitrary path. Compare sets with Bazel on equivalent rules,
and test shortest paths separately.

[Skyframe](https://bazel.build/reference/skyframe) registers dependencies
and can retry a computation when values become available. S0 has no such
scheduler. A dangling declared edge makes the graph invalid. A changed
file without a known owner leaves the claim unknown. The
[cache test](https://github.com/bazelbuild/bazel/blob/e80d688298de191d0aafbc06a2e89377ec5347a1/src/test/java/com/google/devtools/build/lib/actions/ActionCacheCheckerTest.java#L426-L449)
also distinguishes a change to a used environment variable from an unused
one. Hold the graph fixed and change a used variable in an execution test.
The action may need to run again even when the graph verdict stays proved.

### Blood separates decoding, validation and editing

[Blood 0.0.25](REFERENCES.md#blood) parses a data expression before
`pkg_package` checks its meaning. Its editor validates the manifest and
round-trips the proposed dependency before accepting even an unchanged
rendering. Follow that order for typed edits. Reject a malformed unrelated
entry even when the requested edge already exists. On a valid current
base, a second application should preserve every byte, including CRLF.
Keep the source spans for edits separate from the sorted graph for checks.

For S0, use decoded records and dense indices. Blood's
[graph package](https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/pkg/graph/README.md)
offers cycle detection and BFS trees. Before adding a dependency, compare
its traversal order and multi-owner behavior with a queue of indices and
sorted consumer lists. A generic graph can represent self-loops and
parallel edges. Validate the language's rules at the boundary.

### Rattle explains the limit of a static check

[Rattle's command completion and hazard logic](REFERENCES.md#rattle)
combine recorded reads at command start and writes at completion.
Two readers can coexist. Two required writers conflict. If a reader
starts while a producer is still writing, a declared dependency alone
cannot tell us which bytes it observed. Speculation also affects whether
Rattle can recover. Its example prints a possible hazard without requiring
it on every run. Use deterministic synthetic traces to test that case
when execution evidence is available. See the
[formal model](https://arxiv.org/abs/2202.05328) for its assumptions.

In Diamond no command needs to run. The added edge alone invalidates
the promise. Conversely, an undeclared read of a generated file can escape
a static check entirely. Report execution evidence separately.

## Checker contract

Call [check_impact](../../src/proof/impact.blood) with a decoded `Graph`, complete
changed source paths and a protected list of allowed targets. It borrows
its inputs and does no I/O. Use it for bounded graphs with exact file
ownership. The demo only adds an edge. A caller that cannot establish
complete changes, detects removed ownership or encounters an unmodeled
configuration change must report `unknown` before calling this routine.

- Names have 1 to 64 ASCII letters, digits, dots, underscores or hyphens
  and start with a letter or digit. Each allowed target must exist.
- Paths use exact Linux project-relative spellings. Empty, dot and parent
  segments, backslashes, C0, DEL and C1 control characters and a leading hyphen
  are invalid. No directory expansion, glob matching or symlink resolution
  occurs. Changed paths and allowed targets have set semantics. A complete
  empty change set affects nothing.
- Duplicate targets, repeated dependencies or inputs within one target,
  unresolved references, malformed paths and cycles produce `invalid`.
  Unowned changes produce `unknown` on otherwise valid inputs. Both give
  a diagnostic and leave the affected set and witness empty.
- `proved` and `refuted` return the exact sorted affected set. Only
  `refuted` includes a path. Run `just test` to compare against all 64
  edge subsets for one four-node topological order, 16 source subsets
  and 16 allowed subsets. This is a bounded check of the algorithm.

## Algorithm and failure cases

1. Validate all declarations, exact relative paths, edge endpoints and
   acyclicity, including disconnected components. Keep diagnostics stable
   under input permutation. Reject a malformed graph before checking impact.
2. Scan all inputs for changed paths and collect every owner before
   drawing a conclusion. For S0, return `unknown` if any owner list is
   empty, even if a different path has a known owner.
3. Enqueue all distinct owners in byte order. Visit direct consumers in
   byte order, marking each on insertion. Save the first predecessor.
   The first disallowed target dequeued gives the shortest violation,
   breaking ties by the whole path. Continue to compute the full set.
4. Emit visited names in target order. After sorting, indexing and input
   matching, traversal is linear in targets and edges. A successful check
   can supply the exact set as a [closed set](PROOF.md#how-to-verify-a-certificate).

| Case                                                                   | Expected observation                                                   |
| ---------------------------------------------------------------------- | ---------------------------------------------------------------------- |
| Original Diamond                                                       | Only formatter is affected.                                            |
| Add formatter to parser's dependencies                                 | The witness ends at parser. The affected set also contains compiler.   |
| Add the reverse edge too                                               | The graph is invalid even with every target allowed.                   |
| Both parser and formatter own the changed file, only formatter allowed | The shortest witness consists of parser alone.                         |
| Two equally short violations through different owners                  | The bytewise smaller path wins regardless of declaration order.        |
| Remove an input or change an unmodeled configuration                   | Return unknown until both snapshots and the change kind are supported. |

At this stage, syntax work had to wait until a typed operation on existing data could
be evaluated against the same contract. The [syntax](ROADMAP.md#s3-try-buildsangulum)
exists since then. The useful comparison is whether agents repair more tasks correctly
with fewer retries. See the [experiment plan](ROADMAP.md#s6-measure-the-agent-workflow).

## Version 1 certificate

The [Blood API](../../src/proof/certificate.blood) takes a trusted `Claim`.
The host provides the base and candidate graphs, the authorized edit,
the complete source change set and the protected allowed set. The host
must establish these independently of the submitted bytes. The two
graphs identify declarations, not repository revisions or source contents.
The allowed set is the complete policy in this experiment.

1. Validate the base and compute its result. Replay the named
   `add_dependency` operation on a copy. An existing edge is a no-op.
   Require the canonical result to equal the entire trusted candidate.
   A different transition, including an unrelated input change, is invalid
   for this operation. The host still handles ownership removals before
   entering this single-operation protocol.
2. Check the candidate. A cycle or unresolved edge invalidates it. An
   unknown or invalid result on either graph prevents issuance.
3. Encode the record as compact UTF-8 JSON with Blood 0.0.26
   `std.json.encode` in struct declaration order and append one LF.
   The fields are `version` (1), `claim`, `before` and `after`. The latter
   two contain S0 results, including the exact affected set and path.
   Sort targets by name and each inputs and deps list by bytes. Reject
   duplicates in declarations. Sort and deduplicate the changed and
   allowed sets. Keep witness paths in traversal order.
4. The verifier reconstructs these bytes from trusted data and compares
   them directly. It never parses a graph or policy from the submission.
   Extra keys, truncation, changed witnesses and different versions fail.
   After a match, only a `proved` candidate permits the claim. A matching
   `refuted` result explains the refusal.

This protocol shares the S0 implementation and its possible defects.
It works without the planner and requires no separate proof language.
A certificate proves no authorship, freshness of a build or completeness
of the declared graph. The [path enumeration tests](../../src/proof/diamond_tests.blood)
are an independent bounded comparison of the shared algorithm.

### Verification cost

On x86-64 Linux, Blood 0.0.25 at `-O3` measured the four-target Diamond
case with the following command. The [benchmark](../../src/proof/certificate_bench.blood)
starts with decoded inputs and a precomputed submission. File I/O and
process startup are excluded. [Tests](../../src/proof/certificate_tests.blood)
compare the benchmark's emitted bytes with the fixture's.

```sh
blood --frozen bench --samples 9 --warmup-ms 100 --min-ms 50
```

| Operation                                           | Median per iteration |      p95 |
| --------------------------------------------------- | -------------------: | -------: |
| Two S0 closures                                     |             2,490 ns | 2,881 ns |
| Verify the 956-byte record, including both closures |             3,790 ns | 4,241 ns |

Verification cost about 1.52 times as much on this input. The extra work
includes edit validation, canonical encoding and comparison. Use S0 for
the local decision. Export a record for review or replay when that extra
context is useful. The full record grows with both graphs. This small
sample gives no estimate of performance on a large workspace.
