# Roadmap

The milestones below describe how the language and its checks came about and what
each had to show. `BUILD.sangulum` has since replaced the JSON manifest of
Sangulum Build. The checks of agent edits remain experimental.

## Open work before a stable release

- Test larger graphs and measure when replaying a complete certificate
  becomes too expensive.
- Expand the one-task pilot with independent examples and repeated runs.
  Investigate the false acceptances recorded in the [pilot](WORKFLOW.md#diamond-comparison).
- Specify how future syntax and certificate versions remain readable.
  Keep both experimental until compatibility tests exist.

## S0 Check one claim

**Implemented for decoded records.** The [pure Blood checker](../../src/proof/impact.blood)
validates the full graph and computes impact and a shortest violating path.
The [demo](../../src/cli/lang.blood) runs both graphs from the [Diamond fixture](../../examples/diamond.json).
See the [checker contract](IMPLEMENTATION.md#checker-contract)
for scope limits and the [proof rules](PROOF.md) for the claim.

The [reference test](../../src/proof/diamond_tests.blood) compares the checker with
independent path enumeration on Diamond and 16,384 small graph cases.
[Validation and ordering tests](../../src/proof/impact_tests.blood) cover cycles,
missing and duplicate declarations, shared inputs, undeclared files
and all 24 target orders for a tie between shortest paths.

## S1 Make the certificate independently checkable

**Implemented for one dependency addition.** The [version 1 verifier](../../src/proof/certificate.blood)
recomputes both closures from trusted inputs and compares the entire
canonical record. See [measurements and limitations](IMPLEMENTATION.md#version-1-certificate)
and [tampering tests](../../src/proof/certificate_tests.blood). Keep direct computation
for local decisions and export the explanation when another process needs
to check it. Revisit compact witnesses only if graph size warrants it.

## S2 Offer typed edits to agents

**Implemented** for [dependencies](../../src/changes/edit.blood) and [inputs](../../src/changes/inputs.blood)
with tests for [both](../../src/changes/edit_tests.blood) [operations](../../src/changes/inputs_tests.blood).

Support a narrow set of operations on named targets, beginning with
`add_dependency`. Each edit carries the expected base identity. Apply it
to a candidate in memory. Keep protected rules in a separate trusted
input. Reject stale, ambiguous or unauthorized edits atomically.

**Exit.** A second application against a stale base fails without writing.
An already satisfied request against the current base is a no-op. Unrelated
source bytes survive. A failed operation names the reason and, as far as they are known,
the target and field.
Compare against [Blood's editor and Bazel's tooling](REFERENCES.md).

## S3 Try BUILD.sangulum

**Implemented.** The [parser](../../src/language/syntax.blood) and the [formatter](../../src/language/format.blood)
are the only front end of Sangulum Build, which [builds itself](../../BUILD.sangulum) with it.

A small declarative grammar has explicit dependencies, comments, source spans and a
formatter. Evaluation is deterministic. Macros, shell commands and arbitrary
expressions stay out of it.

**Exit.** Equivalent JSON and language inputs yielded the same action plans before
the JSON manifest was removed. Parsing a formatted file preserves meaning and comments,
and formatting twice yields identical bytes. Malformed input reports a stable error
with line and column. In the [pilot](WORKFLOW.md#diamond-comparison), models made more
mistakes when they edited the text directly than with the typed operation, so agents
should use [`add_dependency` and `add_input`](WORKFLOW.md#edit-a-manifest).

## S4 Recheck concurrent edits

**Implemented for dependency changes and new inputs.** [Replay](../../src/changes/merge.blood) and [tests](../../src/changes/merge_tests.blood) require host-provided changes and stay inconclusive about removed inputs.

Replay each edit's protected obligations on the candidate merged graph.
Check removed dependencies against the base too. Detect conflicts between
changes to files, graph edges and rules. Compare with [Rattle's treatment
of execution hazards](REFERENCES.md#rattle).

**Exit.** Cover a clean merge, a newly formed cycle, an expanded impact
without a cycle and a removed input. Report which obligation failed and
which changed edge explains it. Never reuse a verdict for another candidate.

## S5 Connect execution evidence

**Implemented for trusted projects.** See the [adapter](../../tools/evidence.py) and [integration tests](../../tools/test_evidence.py).

Use versioned data at the Sangulum Build boundary. Pass reviewed plans
to the existing execution path. Record toolchain, inputs, environment,
test freshness and artifact identity independently of graph certificates.
See [Bazel's cache checks](REFERENCES.md#bazel).

**Exit.** Demonstrate a static pass followed by a failing test, a cached
artifact without a fresh test, a changed toolchain and a missing execution
record. The report distinguishes all four. An isolated directory alone
cannot substantiate a network or process isolation claim.

## S6 Measure the agent workflow

**Pilot complete.** The [24 runs](../../benchmarks/diamond.json) compare one synthetic task on three models. See the [protocol and findings](WORKFLOW.md#diamond-comparison). A broader comparison remains open.

Use identical tasks, models, tool access, budgets and source revisions.
Compare direct edits of the text with typed edits.
For compatible graph tasks include Bazel with Buildozer and query support.
Disclose differences in rules and tool availability. Measure generation,
retries, checking and execution separately.

| Question                           | Measure                                                                          |
| ---------------------------------- | -------------------------------------------------------------------------------- |
| Did the solution work?             | Independently verified tasks within budget, false acceptances and false refusals |
| Was it easier for the agent?       | Tokens per verified task, retries and tool calls                                 |
| Was feedback faster?               | Median and tail time to first correct solution, cold and warm runs               |
| Did concurrent edits remain valid? | Missed conflicts and unnecessary rejections after merge                          |

**Exit.** Publishable results include pinned inputs, unsuccessful attempts,
raw measurements and repeat runs. Investigate every false acceptance
before expanding the language. Prefer the smallest interface that improves
verified completion or reduces cost at equal correctness.
