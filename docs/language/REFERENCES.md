# Implementation guide for agents

Pick a question, trace one function and read its tests. Write down the
invariant, a counterexample and how to test it in Blood. Each core source
link pins a revision so the example remains reproducible as upstream changes.

| Your task                           | Start here        | Bring back                                   |
| ----------------------------------- | ----------------- | -------------------------------------------- |
| Identify a conflict between edits   | [Rattle](#rattle) | A trace that breaks an assumption            |
| Parse and edit a target safely      | [Blood](#blood)   | A round-trip test and a precise refusal      |
| Explain why work must run again     | [Bazel](#bazel)   | A dependency path and a cache miss reason    |
| Define what a certificate describes | [Nix](#nix)       | A canonical record and an inconsistent input |

## Rattle

[ndmitchell/rattle](https://github.com/ndmitchell/rattle) explores a forward
build system that can learn from command traces. Read
[Forward Build Systems, Formally](https://arxiv.org/abs/2202.05328) for the
assumptions behind the formal model.

1. In [Server.hs](https://github.com/ndmitchell/rattle/blob/3c935ca004ec8557ad6edb92d42f8bdf5bc78f46/src/Development/Rattle/Server.hs#L359-L384), follow a completed command from its
   trace to `addHazardSet`. Identify information known only after execution.
2. In [Hazards.hs](https://github.com/ndmitchell/rattle/blob/3c935ca004ec8557ad6edb92d42f8bdf5bc78f46/src/Development/Rattle/Hazards.hs#L28-L96), follow `mergeFileOps` through two reads,
   two writes and a mixed pair. Compare required and speculative work.
   Notice where ordering matters.
3. In [Simple.hs](https://github.com/ndmitchell/rattle/blob/3c935ca004ec8557ad6edb92d42f8bdf5bc78f46/test/Test/Simple.hs#L43-L61), read the read/write and restart examples.
   Check which outcomes the example prints and which it asserts.

**Try it.** Sketch a job that reads a generated file while another command
writes it. Contrast that with the [Diamond edit](PROOF.md#walkthrough),
where an added edge changes a promise before execution. Track observed
reads separately. A single observed run cannot establish that every
possible future read is declared.

## Blood

[anomalyco/blood](https://github.com/anomalyco/blood) is the intended
implementation language. These links use [v0.0.25](https://github.com/anomalyco/blood/releases/tag/v0.0.25).
Start with [the compiler's own guide](https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/skills/blood/SKILL.md).
For the matching local toolchain use `blood guide` and `blood guide std`.

1. In [parse.blood](https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/compiler/drive_core/workspace/manifest/parse.blood#L1075-L1110), trace `pkg_decode` from input text to
   validated fields. Compare the [diagnostic tests](https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/compiler/drive_core/workspace/manifest_parse_tests.blood#L1-L40) for unknown
   capability names.
2. In [edit.blood](https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/compiler/drive_core/workspace/manifest/edit.blood#L524-L565), inspect `manifest_upsert_dep`. Find
   validation before mutation, the check that rendered data decodes to the
   same value and the no-op case.
3. In [edit_tests.blood](https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/compiler/drive_core/workspace/manifest/edit_tests.blood#L276-L327), inspect escaped values, CRLF
   preservation, malformed manifests and duplicate fields.

**Try it.** Add a dependency to one target while preserving every unrelated
comment and line ending. Apply it again on the current base and expect zero
byte changes. Separate source-preserving edits from canonical graph encoding.
Treat compiler internals as examples with no compatibility guarantee.

## Bazel

[bazelbuild/bazel](https://github.com/bazelbuild/bazel) separates parsing,
graph evaluation and action execution. Read the [Skyframe guide](https://bazel.build/reference/skyframe)
and trace dependency paths with the [query guide](https://bazel.build/query/guide).

1. Inspect [StarlarkFile.parse](https://github.com/bazelbuild/bazel/blob/e80d688298de191d0aafbc06a2e89377ec5347a1/src/main/java/net/starlark/java/syntax/StarlarkFile.java#L110-L135) and the [syntax error API](https://github.com/bazelbuild/bazel/blob/e80d688298de191d0aafbc06a2e89377ec5347a1/src/main/java/net/starlark/java/syntax/StarlarkFile.java#L60-L76).
   Decide which source locations must survive parsing for an agent to
   repair a field without reprinting the entire file.
2. Read [SkyFunction.compute](https://github.com/bazelbuild/bazel/blob/e80d688298de191d0aafbc06a2e89377ec5347a1/src/main/java/com/google/devtools/build/skyframe/SkyFunction.java#L52-L85) and [Environment.getValue](https://github.com/bazelbuild/bazel/blob/e80d688298de191d0aafbc06a2e89377ec5347a1/src/main/java/com/google/devtools/build/skyframe/SkyFunction.java#L174-L196).
   Trace how a computation requests dependencies and handles missing values.
3. Follow [ActionCacheChecker.mustExecute](https://github.com/bazelbuild/bazel/blob/e80d688298de191d0aafbc06a2e89377ec5347a1/src/main/java/com/google/devtools/build/lib/actions/ActionCacheChecker.java#L589-L650) through a corrupt
   entry and a changed action. Compare [testDifferentEnvironment](https://github.com/bazelbuild/bazel/blob/e80d688298de191d0aafbc06a2e89377ec5347a1/src/test/java/com/google/devtools/build/lib/actions/ActionCacheCheckerTest.java#L426-L449).

**Try it.** Hold source files fixed and vary one declared environment
variable. Explain why the source impact claim can stay true while the
action needs rerunning. For the agent benchmark include
[Buildozer](https://github.com/bazel-contrib/buildtools/blob/main/buildozer/README.md)
as an existing structured editor and
[target-determinator](https://github.com/bazel-contrib/target-determinator)
as an existing comparison across revisions.

## Nix

[NixOS/nix](https://github.com/NixOS/nix) is the implementation repository.
Read [Nix language basics](https://nix.dev/tutorials/nix-language) first.
Focus on the transition from a user expression to a concrete build recipe.

1. Follow [prim_derivationStrict](https://github.com/NixOS/nix/blob/4c5b3e8b459e8eda95d41a876f9890a6a8ec405a/src/libexpr/primops.cc#L1431-L1458) to [the derivation record](https://github.com/NixOS/nix/blob/4c5b3e8b459e8eda95d41a876f9890a6a8ec405a/src/libexpr/primops.cc#L1524-L1545)
   and [the store operation](https://github.com/NixOS/nix/blob/4c5b3e8b459e8eda95d41a876f9890a6a8ec405a/src/libexpr/primops.cc#L1905-L1915).
2. Inspect [the Derivation fields](https://github.com/NixOS/nix/blob/4c5b3e8b459e8eda95d41a876f9890a6a8ec405a/src/libstore/include/nix/store/derivations.hh#L207-L232) and [ATerm decoding](https://github.com/NixOS/nix/blob/4c5b3e8b459e8eda95d41a876f9890a6a8ec405a/src/libstore/derivation/aterm.cc#L829-L904).
   Separate inputs, outputs, builder, platform and environment.
3. Compare [the output-path invariant tests](https://github.com/NixOS/nix/blob/4c5b3e8b459e8eda95d41a876f9890a6a8ec405a/src/libstore-tests/derivation/invariants.cc#L122-L163).
   Identify both a preserved value and a rejected mismatch.

**Try it.** Reorder two dependency declarations and expect the same
canonical graph. Swap two command arguments and preserve that difference
in the action identity. A matching recipe alone says nothing about whether
tests actually ran.

## Further reading

- [CodeStruct, ACL 2026](https://aclanthology.org/2026.acl-long.607/) motivates the
  comparison of named operations with unrestricted file edits. Measure the
  effect on Sangulum tasks separately.
- [Verified three-way merges](https://arxiv.org/abs/1802.06551) gives a stronger
  semantic problem than our graph-only check. Use it to identify claims
  the first checker cannot support.
- [Lean tactics and proof terms](https://lean-lang.org/doc/reference/latest/Tactic-Proofs/)
  illustrate the distinction between finding a proof and checking one.
  A verified checker is a possible later project.
- [in-toto](https://in-toto.io/docs/getting-started/) provides vocabulary for
  recording execution steps and materials. Compare it with the records of the
  [evidence adapter](../../tools/evidence.py).

When refreshing a pin, read the new implementation and related tests,
update the links together and record any changed assumptions in the
roadmap. Include the relevant source link and observed behavior in the
change description.
