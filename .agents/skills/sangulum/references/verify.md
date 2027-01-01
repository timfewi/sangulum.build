# Verify a trusted project

## Before execution

`verify` and `agent verify` execute project code with your privileges.
Review the checkout, selected actions and tools. Keep the tree still
during verification. Separate workspaces control the inputs a command
sees but offer no general protection against hostile code.

- Use a Git checkout with a commit at `HEAD`. Local edits to declared inputs
  are captured for the run. With no commit, use `plan TARGET` or
  `plan --changed PATH` and report the missing prerequisite.
- Check `sangulum engine --json` for `engine.available` and the selected
  path. The default Nix package supplies the Engine and compilers. With
  custom tools, consult the [required variables](../../../../docs/cli.md#verify).
  An explicit `SANGULUM_ENGINE` must be absolute and takes priority.
- Keep `SANGULUM_BUILD_HOME` private, absolute and outside all checkouts
  and Git metadata. By default Build uses `sangulum-build` under
  `$XDG_STATE_HOME` or `$HOME/.local/state`. Keep the same directory
  across runs when measuring reuse. `SANGULUM_HOME` belongs to Engine.

## Run the selection

For a branch based on `origin/main`, inspect the plan first. If execution
is in scope, run the matching verification.

```sh
sangulum plan --since origin/main --json
sangulum verify --since origin/main --stats --json
```

For one target use `sangulum verify hello --stats --json`. To keep actual
files add `--keep-outputs NAME` with a fresh name such as `demo-1`. Build
publishes copies under `$SANGULUM_BUILD_HOME/outputs/NAME/` at the paths
in `artifacts` after success. No outputs means no directory. Without the
option, expect only the report. See the [worked example](../examples/first-build.md#keep-the-result-and-check-reuse).

## Read the evidence

Read stdout and stderr separately. Preserve the command's exit status
when processing JSON. For Build expect schema version 1, the requested
operation and `ok: true` on exit 0. Exit 1 signals failure, 2 signals bad
usage and 128 plus the signal indicates interruption. Commands forwarded
to `lang` and `engine` have their own contracts.

| Field | What it tells you |
| --- | --- |
| `actions[].decision` | `executed` ran here, `reused` took a checked build result, `joined` shared another request's build. Inspect `failed` before dependent `skipped` actions. |
| Test action's `tests` | Check positive `executed`, matching `passed`, zero `failed` and zero `cached`. Count test cases separately from test actions. |
| `artifacts` | Successful verification lists relative output paths and SHA-256 digests. A source check can have no output. |
| `stats.changes.reused` | The planner reused computations. A test here still runs and a missing artifact can still trigger a build. |
| `stats.build_hits`, `stats.build_misses`, `stats.commands` | Build reuse, fresh builds and started commands. Inspect each action's `reason` to explain a difference. |

For a miss, compare inputs, tools, arguments and environment. A Go test
edit can leave the binary unchanged. Blood compiles staged test sources
too. Blood workspaces rebuild every time. `unverified_recipe` and
`unsupported_inputs` can mean a deliberate fresh build. Inspect the
[reuse rules](../../../../docs/reuse.md#build-reuse) before touching state.

## Recover from failure

- **`check_failed`** — Locate the failed action, read its diagnostics on
  stderr and compare its planned inputs with what the command reads.
  A `need_failed` action was blocked by a prerequisite.
- **`tests_unproved`** — Check that selected files contain runnable tests.
  Skips, cached verdicts or incomplete reports can invalidate a run even
  when a test process exits successfully.
- **`engine_unavailable` or `engine_unsupported`** — Check the chosen
  executable and use the matching Engine. `sangulum help engine` describes
  Build's lookup. `sangulum engine --help` shows Engine's own commands.
- **`cleanup_failed`** — Check stderr for the affected run. A later
  request can retry cleanup of an idle run that Build still recognizes.
  Do not delete shared state to force a retry.
- **`output_failed`** — Inspect the publication destination and free space.
  When keeping another output, use a new name. Repeating an existing name
  for a plan with outputs gives `usage`.
