# From an edit to a tested executable

Run these commands at the root of a trusted Sangulum Build checkout on
Linux. With Nix flakes, `nix shell .` opens a shell with the checkout's
CLI and Engine and configures the compilers for `verify`. An installation
of the same version also works.

## Find the two targets

Read [the C manifest](../../../../examples/hello-c/BUILD.sangulum).
The library `greeting` owns the function and header. The program `hello`
supplies `main` and the test, and declares `needs [greeting]`.

```sh
sangulum --version
sangulum lang graph examples/hello-c/BUILD.sangulum
sangulum affected --project examples/hello-c --changed src/greeting.c
sangulum explain hello --project examples/hello-c --changed src/greeting.c
```

You can ask about an edit without changing a file. Here the answer names
`greeting` and `hello`. The path `greeting, hello` explains why a change to
the function can change the program. Try `--changed src/main.c` instead.
Only `hello` is affected.

## Read the plan before running it

```console
$ sangulum plan hello --project examples/hello-c
greeting:build
hello:build
hello:test
```

Add `--json` to see the inputs and outputs. The first action checks the
library without producing an archive. The second builds `build/hello`
from both sets of sources. The third runs the test with its own `main`.

## Keep the result and check reuse

Only continue if running this project is authorized. Check that the Engine
backend is available. Use a fresh private directory outside the checkout
and Git metadata. Stop if either step fails.

```sh
sangulum engine --json &&
  state=$(mktemp -d) &&
  export SANGULUM_BUILD_HOME="$state"
```

```sh
sangulum verify hello --project examples/hello-c --keep-outputs demo --stats &&
  "$SANGULUM_BUILD_HOME/outputs/demo/build/hello"
sangulum verify hello --project examples/hello-c --stats --json
```

The program prints `Hello, Sangulum!`. With the pinned tools, unchanged
inputs and the same state directory, expect two build hits and one freshly
passed test on the second run. The two build decisions are `reused` and
the test decision is `executed`. The saved copy stays in `outputs/demo`.
Use a fresh name to keep another copy.

## Try a stricter question

Does every affected target declare a test of its own? These two requests
change only the path. Both are simulations and run no project commands.

```sh
requests=.agents/skills/sangulum/examples/requests
sangulum agent plan --project examples/hello-c --json < "$requests/program.json"
sangulum agent plan --project examples/hello-c --json < "$requests/library.json"
```

| Request | Expected result | Why |
| --- | --- | --- |
| [Program edit](requests/program.json) | Exit 0, `tests: ["hello:test"]` | Only `hello` is affected. The plan still includes `greeting:build`. |
| [Library edit](requests/library.json) | Exit 1, `missing_coverage` | `hello:test` is selected, but `missing_tests` lists `greeting`. |

For a real library edit, report that gap. If direct tests are required,
give the library a meaningful test and declare it there, then repeat the
same request. Changing the reported path would hide the gap.
See [agent requests](../references/agent.md) for the handoff.
