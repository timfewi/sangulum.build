# Choose what to check

## Trace one file

In the [Diamond project](../../../../fixtures/diamond/BUILD.sangulum), the
parser and formatter both use the core. The compiler uses the parser.
Run from the Sangulum Build checkout.

```sh
sangulum lang owners fixtures/diamond/BUILD.sangulum src/parser.blood --json
sangulum affected --project fixtures/diamond --changed src/parser.blood
sangulum explain compiler --project fixtures/diamond --changed src/parser.blood
sangulum explain formatter --project fixtures/diamond --changed src/parser.blood
sangulum plan --project fixtures/diamond --changed src/parser.blood --json
```

| Result | How to read it |
| --- | --- |
| Owner `parser` | `owners` locates an exact declaration, including its file, role and line. |
| Affected `compiler`, `parser` | Start at the edited target and follow its consumers. |
| Path `parser, compiler` | `explain` gives one shortest path. Other edits may also reach the compiler. |
| Independent `formatter` | Sharing a prerequisite does not make the formatter a consumer of the parser. |
| Actions for `compiler`, `core` and `parser` | Planning adds prerequisites. The core is needed even though it was unchanged. |

Read each action's `needs` to see what must succeed first. A build waits
for its direct dependencies' actions. An attached test compiles its own
inputs and can appear before the build. In this example `compiler:test`
comes first. One plan deduplicates common prerequisites.

## Choose a Git baseline

From the project directory, use the actual base ref of the branch.

```sh
sangulum affected --since HEAD --json
sangulum plan --since origin/main --json
```

- `HEAD` selects staged and unstaged edits and new, untracked, non-ignored files.
- `origin/main` also includes branch changes since the merge base with that
  ref. Confirm the ref is available and appropriate for the task. A shallow
  checkout may lack the shared commit.
- Add an ignored, untracked input explicitly with `--changed PATH`. Git
  supplies both names of a rename. Without Git, pass both names yourself.

```console
$ sangulum affected --project fixtures/diamond --changed src/parser.blood --changed src/scanner.blood
compiler
parser
undeclared: src/scanner.blood
```

This models a rename against the old manifest. Use the old manifest and
its lists to find the original owners. Update their declarations, then plan
against the new tree. An old path can remain unknown to the new manifest.
Report the difference when handing off the change.

## Interpret gaps

- `affected` and `explain` compare names with declarations. They can describe
  a deleted file. A directory such as `src` covers the inputs below it.
  Editing a list affects its users. Editing `BUILD.sangulum` affects every target.
- `plan` also checks the actual files and searches for forgotten sources
  across the project. A broken input in another target can block your plan.
  Use the [manifest guide](manifest.md#fix-a-refused-plan) to resolve it.
- `excluded` means deliberately outside the graph. `undeclared` means no
  declaration explains the path. Check who reads unknown files, especially
  resources, headers and generated inputs. A successful empty plan means
  that the graph selected no work. The [agent protocol](agent.md) is stricter.

For full path normalization and error codes see the [CLI reference](../../../../docs/cli.md#changed-paths).
