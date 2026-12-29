# Proof rules

## The claim

Given a fixed graph, a set of changed source paths and a protected upper
bound on impact, **every target reachable from an owner of a changed path
through its consumers must lie within that bound**.

This claim is about declared dependencies. It assumes complete change
information from a trusted source. The set of allowed targets comes from
the task owner or project policy. An agent may request a narrower bound.
It cannot expand the bound, remove a changed path or disable the check.

## Walkthrough

Open [diamond.json](../../examples/diamond.json). It is a reduced graph for
this experiment. It omits package files, commands and test definitions.
The `expected` section is a test oracle. Never use it to derive a verdict.

1. Find each target that declares `src/formatter.blood`. Only `formatter` does.
2. Find every target whose `deps` includes `formatter`. The base has none.
   The affected set is exactly `{formatter}`, within the allowed set.
3. Apply the edit by adding `formatter` to `parser.deps`. Keep the original
   source change and bound fixed. The candidate still has no cycle.
4. Follow consumers again. The edit now reaches `parser` and then `compiler`.
   The shortest violating path is `formatter → parser`. The complete affected
   set in byte order is `[compiler, formatter, parser]`.

The edge stored in the manifest points **from consumer to dependency**.
The impact path runs **from dependency to consumer**. This distinction
matters when checking an agent's explanation.

## Proposed syntax for changes and contracts

`BUILD.sangulum` declares targets like this one.

```text
target parser {
    rule "blood-program"
    entry "diamond.parser.main"
    inputs ["package.blood", "package.lock", "src/parser.blood"]
    tests ["src/parser.blood"]
    outputs ["build/parser"]
    needs [core]
}
```

The rest of this section is a proposal without an implementation. Today an edit
is a call of `add_dependency`, and grants and obligations are JSON files. A coding
agent could propose a single operation against a known base.

```text
change connect_formatter {
    add parser.needs formatter
}
```

The owner of the source edit supplies a separate obligation.

```text
contract formatter_edit {
    changed ["src/formatter.blood"]
    impact only [formatter]
}
```

The host binds these fragments to a base revision, a complete source
snapshot and a policy identity. In a real run it must derive or verify
the changed paths independently. The graph edit and the source edit here
belong to different tasks. We recheck the source task on both graphs.
The graph edit itself needs its own review.

## How to verify a certificate

[Version 1](IMPLEMENTATION.md#version-1-certificate) recomputes the exact
affected set and deterministic witness, then compares the full encoding.
The conditions below also describe what a future compact witness would
need to establish. A valid but longer violating path, or a larger closed
set, cannot substitute for the canonical result in version 1.

Let `D` be the set of direct owners of changed files and `A` the allowed
targets. Validate names, path normalization, unique declarations, resolved
edges and acyclicity first. For the first experiment, support exact,
project-relative file paths only.

| Outcome   | What the checker validates                                                                                              |
| --------- | ----------------------------------------------------------------------------------------------------------------------- |
| `proved`  | A supplied set `S` contains all of `D`, is contained in `A`, and includes every direct consumer of every member of `S`. |
| `refuted` | A path starts at a member of `D`, follows real consumer edges, and ends outside `A`. One target alone can be a witness. |
| `unknown` | The input information is incomplete, a changed source has no declared owner, or the feature is unsupported.             |
| `invalid` | The graph or certificate is malformed, refers to another snapshot or fails its witness checks.                          |

Only `proved` permits the claim. A stale certificate calls for a new check.
A bad witness says nothing by itself about the truth of the underlying claim.

**Why a closed set works.** Every path starts inside `S`. Each further
step stays in `S` by closure. Induction on path length puts the entire
reachable set inside `S` and hence inside `A`. A closed set may contain
extra targets. To report an _exact_ affected set, recompute reachability
or additionally provide a path to each included target.

A direct implementation builds reverse edges and traverses them from all
owners. Use a queue, visit once and keep a predecessor for each discovery.
Order owners and consumers by name to break shortest-path ties. After
indexing and ordering, traversal costs linear time in vertices and edges.

## What must remain trusted

The independent checker reads the base and candidate from trusted inputs
and validates the operation that connects them. Bind a certificate to
the semantics version, both graph identities, the exact source changes
and the protected policy. Recompute those identities from canonical data.
Preserve the order of semantically ordered fields such as command arguments.
A digest identifies bytes. It cannot establish that an assertion is true.

When an input disappears, compare ownership in both snapshots. Until that
case is supported, return `unknown`. Treat unmodeled workspace or build
configuration changes the same way. Keep proof status separate from fresh
test results, artifact comparisons and sandbox enforcement.
