# Inspect and change declarations

`sangulum lang` starts the companion `sangulum-lang`. Use
`sangulum lang --help` for its commands. It reads a manifest with the
lists beside it. Keep each revision together when comparing snapshots.

## Inspect without writing

Run these examples from the Sangulum Build checkout.

```sh
sangulum lang fmt < fixtures/libraries/src/score.files
sangulum lang owners fixtures/libraries/BUILD.sangulum src/score.blood --json
sangulum lang graph fixtures/libraries/BUILD.sangulum
sangulum lang id fixtures/libraries/BUILD.sangulum
```

- `fmt` prints a formatted manifest or list and keeps comments. It reads
  stdin alone. Inspect the result separately before replacing any file.
- `owners` locates exact declarations. Here it points to `src/score.files`
  inside the example. For a removed path, query the earlier snapshot.
- `graph` exposes targets, inputs and dependencies. `id` identifies the
  precise bytes of the manifest and lists. A formatting edit changes the ID.
- `sangulum lang diff OLD NEW --json` compares *declarations*. Moving an
  input into a file list can leave this comparison equal. Look for lost
  test roles as well as added and removed paths. Pass `--json` last to
  `diff` and `owners`.

## Preview a granted change

Use the following examples only with the supplied Diamond fixture. Each
uses a separate [dependency grant](../../../../examples/grant.json) or
[input grant](../../../../examples/grant_input.json) against the original base.
For a real edit obtain the authorized grant independently of the proposed
change. Do not invent a grant to bypass a refusal.

```sh
manifest=fixtures/diamond/BUILD.sangulum
base=$(sangulum lang id "$manifest")
sangulum lang add_dependency "$manifest" "$base" parser formatter examples/grant.json
sangulum lang add_input "$manifest" "$base" parser test src/parser_tests.blood examples/grant_input.json
```

`add_dependency` prints candidate manifest text. The new edge makes
`parser` depend on `formatter`. `add_input` returns JSON with `changed`,
`file`, `text` and the resulting `id`. It chooses a nearby list exclusive
to the target when possible. The new file here is hypothetical. Use
`plan` to check that the declared file exists.

For an authorized edit, recheck the original ID before applying it.
Review the destination and preserve the exact proposed text, including
the final newline. Never redirect output onto an input. Check the new ID,
compare declarations, then plan the affected targets. On `stale_base`
reread the inputs. On `not_granted` stop the edit. On `input_conflict`
resolve the intended test role first.

## Check the impact of a merge

```sh
sangulum lang impact fixtures/diamond/BUILD.sangulum < examples/policy.json
sangulum lang demo
```

The [policy](../../../../examples/policy.json) allows a formatter edit to
reach only `formatter`. The original manifest satisfies it. With the new
edge, that edit reaches `parser` and `compiler` too. `demo` illustrates both
outcomes and can exit 0 while displaying a refutation.

For real snapshots use `sangulum lang merge BASE LEFT RIGHT MERGED < obligations.json`.
Supply the four manifest paths in that order and two independent
[obligations](../../../../examples/obligations.json), left first. This checks
a proposed merge. It never merges files. Use complete exact changed paths.
The planner also considers overlapping paths such as a directory edit.
Read the overall `verdict` and `reason` first. For each item in `checks`,
compare `base`, `branch` and `merged` for that `side`. An empty `checks`
array can mean a cycle prevented replay.

| Command | Exit 0 | Exit 1 | Exit 2 |
| --- | --- | --- | --- |
| `owners` | Owner found | No owner | Invalid input or invocation |
| `diff` | Equal declarations | Different declarations | Invalid input or invocation |
| `impact`, `merge`, `verify` under `lang` | Proved | Refuted | Invalid or undecided |

Only exit 0 permits the corresponding claim. `lang certificate` and
`lang verify` replay the bundled Diamond claim. Use Build's `plan` and
`verify` on the combined change for actual build and test evidence.
See the [language workflow](../../../../docs/language/WORKFLOW.md#replay-two-branches).
