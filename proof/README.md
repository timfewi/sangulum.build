# Exact-file impact

Lean verifies the reference algorithm against its mathematical
specification. Differential testing compares the Blood implementation
against that verified reference. The Blood implementation itself is
not formally verified unless a separate refinement proof establishes
that connection.

## Contract

The subject is [check_impact](../src/proof/impact.blood) on reduced graphs.
[Planner selection](../src/planning/affected.blood) also matches ancestors and
descendants. Here a file matches only itself. Each file can seed many owners.
An edge declared by u naming v carries impact from v to u. Traverse the entire
graph before testing containment. Report all reached names in byte order.
Minimize a violation first by number of vertices, then lexicographically by
the complete sequence of names. A forbidden owner gives a singleton.

The host must supply all changes and protect the bound. The checker cannot
detect an omitted file. A well-formed unowned edit makes the entire result
unknown, even alongside a known violation. Malformed declarations, a cycle
anywhere, an unknown allowed name or a malformed changed path take precedence
and give invalid. Both refusals clear both lists. A complete empty change set
is safe, including with an empty bound. Repeated changes and allowed names
have set semantics. Repeated targets or repeated inputs or dependencies
within one target are invalid.

[Version 1](../src/proof/certificate.blood) recomputes both results, binds
one protected obligation and checks the whole candidate after an idempotent
dependency addition. It can issue a refutation. Only a matching proved
candidate authorizes. [Merge](../src/changes/merge.blood) checks the base,
each own branch and the merged snapshot. Comparing both branches for the
same changes is a mathematical experiment. In a real replay the two
obligations must have disjoint changes. Removals have separate semantics.

## Reproduce

Run `nix develop -c just verify` from the repository root on Linux for the
full suite. It runs the proof tests and differential comparison together
in the locked proof shell with Lean 4.37.1 and Lake. A failure stops verification.
To run individual checks, enter that shell directly. There are no external Lake packages.
Once the Nix inputs and binaries are available locally, add `--offline`
to `nix develop`. No global installation, services or CI are required.

```sh
nix develop .#proof
just prove
just proof-audit
just proof-test
just differential
just proof-benchmark
```

`prove` checks the version and runs `lake build` in this directory, including
the checker and [audit](Audit.lean). `proof-audit` also replays the project
declarations with Lean's kernel via `leanchecker` and runs two negative controls.
`proof-test` includes these steps, [record tests](Tests.lean) and
[CLI tests](../tools/test_impact.py). `verify` combines the existing
`check`, self-build, proof tests, differential suite, full Blood suite and
Engine evidence tests. Benchmarks are separate. Lake artifacts stay in
`proof/.lake/`. The comparison adapter lives in `build/impact-batch`.

## Independent checker

From the repository root inside the proof shell, run the following command.
The example exits with 1 because the consumer chain reaches the compiler.

```sh
cd proof
lake exe impact-check <<'JSON'
{
  "graph": {
    "targets": [
      {"name":"formatter","inputs":["src/formatter.blood"],"deps":[]},
      {"name":"parser","inputs":[],"deps":["formatter"]},
      {"name":"compiler","inputs":[],"deps":["parser"]}
    ]
  },
  "changed":["src/formatter.blood"],
  "allowed_targets":["formatter","parser"]
}
JSON
```

```json
{"affected":["compiler","formatter","parser"],"path":["formatter","parser","compiler"],"verdict":"refuted"}
```

[Check.lean](Check.lean) reads one UTF-8 JSON object from standard input.
All three target fields are required. Supply unique object keys and only
the documented fields. Neither duplicate JSON keys nor extra fields are
a supported validation contract. Decoding errors return invalid.
Use `.lake/build/bin/impact-check --batch` for one compact object per line.
The exit code is 0 for proved, 1 for refuted and 2 for invalid or unknown.
Batch mode returns the maximum code, or 2 on empty input. Only 0 permits
a claim. Treat any execution failure as a refusal. The interface checks
impact only and does not decode Blood certificates.

[Validation](Sangulum/Validation.lean) requires ASCII alphanumeric initial
characters and permits alphanumerics, dot, underscore and hyphen thereafter
(up to 64 bytes). Paths are project-relative and cannot start with a hyphen,
contain backslashes, C0, DEL or C1 controls, or contain empty, dot or parent
segments. No path expansion or filesystem access occurs. Each dependency must
resolve. Shared inputs across targets are valid. Kahn's algorithm checks all
components. Disconnected components without owners contribute no impact.
An empty bound admits only empty impact.

## Mathematical specification

In [Model.lean](Sangulum/Model.lean), V is the list of declared names viewed
as a set. F is the union of the declared input lists. C and A denote file
and target lists interpreted by membership. No ordering is required.

- `DependsOn g u v` means a row named u lists v in its dependencies.
  `Consumer g v u` reverses the arguments. Validated graphs have both endpoints in V.
- `Owner g c v` requires a row named v and a file in both its inputs and C.
  Call this set D. `Reach g d` is inductively generated by reflexivity
  and a consumer step. `closure g S` starts with S intersected with V.
- `Affected g c` is the closure of D. It is the least fixed point of
  Φ(S) = D ∪ {u | ∃ v ∈ S, DependsOn(u,v)}. The policy is Affected ⊆ A.
- `Walk` constructs nonempty paths by starting with an owner and extending
  by one consumer at a time. `Violation` additionally requires a forbidden
  endpoint. `Shortlex` compares lengths and then forward lists of strings.

### Why the search works

[Algorithm.lean](Sangulum/Algorithm.lean) constructs a reverse hash index,
collects all seeds and sorts them by name. Its queue holds the current
layer and the reversed next layer. Predecessor lists share tails. Blood
marks on enqueue. Lean settles on dequeue, so several pending routes can
offer the same endpoint. Only the first settles it or generates children.
The well-founded measure is the lexicographic triple of remaining vertex
count, next layer size and current layer size. Settling, advancing and
skipping respectively decrease those components. No fuel or DAG assumption
is needed. Graph validation rejects cycles separately.

The [invariant](Sangulum/Correctness.lean) accounts for every seed and each
extension of a settled route. Each is pending or covered by an equally good
or better settled route to the same endpoint. Siblings are ordered by name.
For different parents at the same depth, their first unequal name determines
the order of **all** their children. Induction on arbitrary walks lifts local
coverage to global optimality. The first forbidden route is therefore canonical.
The bound is applied to the completed traversal. No path enumeration is needed.

## Theorem index

All identifiers are in `Sangulum`. Set equalities use membership equivalence
or equality of predicates. Returned name lists are sorted and duplicate-free.

| Claim | Lean declarations |
| --- | --- |
| Least fixed point | [phi_mono, affected_fixed, affected_least_fixed](Sangulum/Model.lean) |
| T1–T2 Owners and consumers | [direct, consumer_closed, seeds_correct, users_correct](Sangulum/Correctness.lean) |
| T3–T6 Soundness, completeness, exactness and minimality | [sound, complete, impact_exact, minimal](Sangulum/Correctness.lean) |
| T7–T8 More changes or dependencies | [changed_mono, Extends, dependency_mono](Sangulum/Algebra.lean) |
| T9 Target closure | [closure_idempotent](Sangulum/Model.lean) |
| T10–T11 Empty and union | [empty_changes, union_impact](Sangulum/Algebra.lean) |
| T12 Row, input and dependency permutations | [target_permutation, declaration_order, impact_sorted](Sangulum/Algebra.lean), [impact_unique](Sangulum/Correctness.lean), [witness_order](Sangulum/Witness.lean) |
| T13 Ready inputs and validation gate | [reported_set, proved_iff, proved_policy, refuted_iff, only_ready](Sangulum/Verdict.lean), [check_proved](Sangulum/Validation.lean) |
| T14 Wider bound | [policy_mono](Sangulum/Algebra.lean) |
| T15 Finite execution, including cycles | [erase_decreases, search, Execution, search_terminates](Sangulum/Algorithm.lean) |
| Witness validity and existence | [singleton_violation, violation_nonempty, violation_internal, witness_valid, witness_exists, no_violation](Sangulum/Witness.lean) |
| Path minimality and ties | [parent_order, routes_correct](Sangulum/Correctness.lean), [best_to_endpoint, best_violation, shortest, canonical](Sangulum/Witness.lean) |
| Additions and no-op | [add_edge, add_extends, existing_noop, add_idempotent, all_edges, additions_mono](Sangulum/Edits.lean) |
| Semantic verification | [authorized_iff, certificate_bound, verified_edit, certificate_sound, verify_record_sound, refuted_denied](Sangulum/Certificate.lean) |
| Closed supersets | [closed_certificate, closed_not_exact](Sangulum/Certificate.lean) |
| Merge | [branches_in_merge, replay_iff, merge_authorized, Example.acyclic, Example.counterexample](Sangulum/Merge.lean) |

## Certificates and concurrent edits

`verifyRecord` compares decoded canonical records. Start with sorted, validated
snapshots and canonical change and policy sets from the host. The function
checks validation statuses, the operation and endpoints, the entire candidate,
version 1, claim and both recomputed results. Only dependency lists can need
sorting after the single edit. A pre-existing edge is a no-op on a unique-name
graph. Record equality models the semantic content of the exact byte comparison
in [Blood](../src/proof/certificate.blood). Serialization, canonicalization of
incoming data and protection from stale or forged host inputs are separate.
A closed superset suffices for containment. Two isolated vertices, only one
of which owns the change, show why a closed set can overstate exact impact.

`Extends` fixes membership and ownership and preserves every edge. `all_edges`
characterizes a list of additions. Concatenating the two lists realizes their
union, even with repeated edges. Each branch's impact is contained in the
merged impact for the same changes. With formatter and parser allowed, adding
parser → formatter and compiler → parser separately is safe. Together they
give the violating path above. The proof supplies a strict rank for acyclicity.
Replay presupposes validated snapshots, supported rules and host checks,
including disjoint changes. It requires success on each base, own branch
and joint result. The [Blood regression](../src/changes/merge_tests.blood)
assigns the file to each side in turn. No monotonicity result covers removals.

## Differential comparison

[The driver](../tools/impact_compare.py) sends identical JSON batches of up
to 1,024 requests to the native Lean binary and a [development-only Blood
entry point](../src/cli/impact_batch.blood) that calls `proof.check_impact`.
The adapter's exit code reports transport success only. Never use it to
authorize a claim. Python checks the verdict, exact sorted set and entire
path, including length and tie order, and checks witness ownership, edges
and endpoint directly. Blood diagnostic wording is outside the comparison.

[Cases](../tools/impact_cases.py) include both Diamond snapshots, the impact
regressions, all 64 × 16 × 16 four-target combinations, random DAGs with
permutations, the three-target example, concurrent additions and large
shapes. Seed 23049 drives the DAGs and seed 23050 the concurrent edits.
The two inputs for Diamond come from the base and declared edit alone.
Only the harness reads `expected`. The existing independent Blood path
enumeration remains part of the repository tests.

The driver stops on the first mismatch. Its JSON report includes the zero-based
index, original request, both results and a greedy reduction for non-oracle
mismatches. Feed either request directly to the checker. Transport errors
identify the batch start. Rerun the same recipe in the pinned shell to replay
the stream. [Measurements](MEASUREMENTS.md) include startup and JSON costs.

## Coverage and trust

| Status | Scope |
| --- | --- |
| Formally proven | Finite reference search, exact impact, policy on ready inputs, canonical witnesses, semantic record authorization, additions and replay |
| Differentially tested | Blood and Lean verdict, affected list, path and shared validation behavior for reduced requests |
| Assumed | Trusted snapshots, complete changes, protected policy, canonical certificate inputs, validation and representation correspondence |
| Outside the current model | Planner overlaps, ownership changes, removals, rule edits, undeclared runtime reads, build correctness and authentication |
| Not yet implemented | Refinement proof for the production Blood code and a verified byte-level certificate codec |

The mathematical trust base is Lean's kernel, its primitive definitions and
the standard axioms `propext`, `Quot.sound` and `Classical.choice`. The audit
collects transitive dependencies for every declaration imported from
`Sangulum`, its submodules and `Check`. An unexpected axiom fails the build.
[Negative controls](../tools/impact_audit.sh) check a theorem using a new
axiom and an unfinished theorem in separate stdin compilations. Kernel
replay uses the same Lean installation. It is an additional check of the
compiled declarations, not an independent foundation.

Running native code additionally trusts the Lean compiler, runtime, native
toolchain and OS. The CLI trusts decoding, UTF-8 conversion, validation,
output encoding and resource availability. The ordering proof uses Lean's
list and string orders. Correspondence with Blood's byte ordering on valid
ASCII names is tested. It is not a theorem about UTF-8 implementations.
Only use bounded trusted development inputs. A host that cannot establish
complete changes or stable ownership and rules must refuse the claim before
invoking the checker.

A next refinement step is to model Blood's dense name indices, reverse
adjacency vectors, enqueue marks and parent array. Relate each first mark
to the first queued offer for that name, then prove that following parent
indices reconstructs the settled Lean route. Connecting that model to
Blood source requires a semantics for the relevant Blood operations or
verified translation. Independently checking each emitted result can give
per-input assurance while that work remains open.
