# Sangulum Build CLI

This page describes every command. Two more pages complete the reference:

- [Manifest](manifest.md) for the file `BUILD.sangulum`, its rules and the languages
- [Reuse and incremental builds](reuse.md) for what `verify` keeps between two requests

The examples run in a checkout of this repository with the [installed](#installation) command.

```text
Sangulum Build 0.0.18
Build and test exactly what a change affects.

Usage
  sangulum COMMAND [OPERAND...] [OPTIONS]

Understand a change
  affected   List the targets that changed files affect
  explain    Show how changed files reach one target

Build and test
  plan       Show the build and test actions of a target in order
  verify     Run the plan: reuse equal builds, run every test

Tools
  engine     Check the Engine or run one of its commands
  lang       Format, compare and edit manifests

Options
  --project DIR   Directory of the project instead of the current one
  --json          Print one JSON object, also for errors
  -h, --help      Show this help, or that of a command
  -V, --version   Show the version

`sangulum COMMAND --help` explains one command. Exit status: 0 for success, 1 for a
failure, 2 for wrong usage and 128 plus the signal after an interruption.
```

| Command                                         | Result                                                             |
| ----------------------------------------------- | ------------------------------------------------------------------ |
| [`affected --changed PATH ...`](#affected)      | Targets affected by the given paths                                |
| [`explain TARGET --changed PATH ...`](#explain) | How those paths relate to a target                                 |
| [`plan TARGET`](#plan)                          | Ordered build and test actions                                     |
| [`verify TARGET`](#verify)                      | Results of running the plan and hashes of successful build outputs |
| [`engine`](#engine)                             | Availability of the Engine, or the answer to one of its commands   |
| [`lang COMMAND`](#lang)                         | A manifest that is formatted, compared, edited or checked          |

`sangulum COMMAND --help` and `sangulum help COMMAND` explain one command with its options and an
example. For `engine` and `lang`, only the second form does. The first one starts the other program, which
shows an overview of its own commands and also decides about `--help` behind them.

`-h` and `--help` only ask for help as the first or second word, where `--json` does not count. Further
back they can be the value of an option. Write `./-h` for a file of that name. On a terminal the help
has bold headings and colored names, unless `NO_COLOR` is set to anything but an empty text or `TERM` is
`dumb` or missing.

Arguments must be valid UTF-8, also those for [`engine COMMAND`](#engine) and [`lang COMMAND`](#lang).
These two belong to other programs with options, output and exit statuses of their own. For
all other calls the following holds.

- Options can come before or after the command. `--project` defaults to the current
  directory. Repeat `--changed` for each path.
- If set, `SANGULUM_BUILD_HOME` must be an absolute path.
- `--json` prints one JSON object on stdout, whose field `operation` names the command.
  Diagnostics go to stderr. A request for help always prints text, and `--version` does not
  accept `--json`.
- Exit status is 0 for success, 2 for usage errors and 1 for other failures.
  An interrupted run returns 128 plus the signal number.

## Installation

The flake has three packages for Linux on x86-64-v3. Those for arm64 are defined as well, but no test
builds them.

| Package    | Contents                                                                                              |
| ---------- | ----------------------------------------------------------------------------------------------------- |
| `default`  | `sangulum`, `sangulum-lang` and `sangulum-engine` with the tools and compilers for all languages      |
| `programs` | The same three programs alone, which take tools and [variables](#verify) from their environment       |
| `engine`   | `sangulum-engine` at the revision that this version was checked with                                  |

```sh
nix profile install github:timfewi/sangulum.build
```

This installs `default`. Append `#programs` for the small package instead. A profile can only have one of
them, because their programs have the same names.

In `default`, a variable that is set wins over the one of the package, so `SANGULUM_GO_V1_PATH` can name
another Go. Tools on `PATH` come before those of the package, except for GNU tar, coreutils and findutils, which
the Engine needs. The licenses are in `share/licenses`.

A flake of your own pins the version. Add the package to the development shell of a project, and
everybody who works on it, person or agent, calls the same `sangulum`:

```nix
{
  inputs.sangulum.url = "github:timfewi/sangulum.build";
  outputs =
    { nixpkgs, sangulum, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
    in
    {
      devShells.${system}.default = pkgs.mkShell { packages = [ sangulum.packages.${system}.default ]; };
    };
}
```

## Engine

[Sangulum Engine](https://github.com/timfewi/sangulum.engine) runs the commands of a plan in
workspaces of their own. It is a program with the name `sangulum-engine`. Build takes the first of these:

1. the program at the absolute path in `SANGULUM_ENGINE`,
2. `sangulum-engine` in the directory of the running `sangulum`, with links followed,
3. the first `sangulum-engine` in an absolute directory of `PATH`.

In the last two places a regular file counts if anybody may execute it and its path is valid UTF-8. Build
does not look further if the program that it found cannot start, for example because this user may not
execute it. That is an error, just as if `SANGULUM_ENGINE` names such a program. An empty `SANGULUM_ENGINE`
counts as not set.

`engine` alone asks this program for its capabilities and reports whether its default
backend is available. It creates no files and needs no state directory.

```console
$ sangulum engine
/opt/sangulum/bin/sangulum-engine: backend directory is available
$ sangulum engine --json
{"schema_version":1,"operation":"engine","ok":true,"engine":{"path":"/opt/sangulum/bin/sangulum-engine","backend":"directory","available":true}}
```

`engine COMMAND` starts a command of the Engine. `sangulum-engine` replaces the running process and gets all
arguments behind `engine`. Its environment, streams, JSON and exit status pass through unchanged. A
`--json` before `engine` becomes its first argument. Set `SANGULUM_HOME` for it as its
[reference](https://github.com/timfewi/sangulum.engine/blob/main/docs/cli-v1.md) says.
`sangulum engine --help` lists its commands, while `sangulum help engine` explains this command of Build.

```sh
sangulum engine list --json
```

For `engine` alone and for `verify`, Build starts the Engine without a shell and reads its JSON v1
response strictly. The Engine's diagnostics go to stderr.

| Error code                | Cause                                                                                                                                                     |
| ------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `usage`                   | `SANGULUM_ENGINE` is not an absolute path or not valid UTF-8.                                                                                             |
| `engine_unavailable`      | There is no Engine in any of these places, it cannot start or does not answer within 10 seconds, or it reports an error or an unavailable backend.        |
| `engine_invalid_response` | The answer is not exactly one JSON object, is longer than 1 MiB, names another operation, has a missing or mistyped field or contradicts the exit status. |
| `engine_unsupported`      | The answer has another schema version than 1.                                                                                                             |

Additional fields are ignored. The flake pins the revision of the Engine that this version was
checked with.

## Lang

`lang COMMAND` starts `sangulum-lang` from the directory of the running `sangulum` in the same way. That program
formats, compares and edits manifests and checks what an edit may affect. See the
[language guide](language/README.md) and `sangulum lang --help`. A `--json` before `lang` becomes the last
argument, where the program expects it. If it is missing or cannot start, the error code is
`tool_unavailable` and the exit status 2, because 1 stands for a refuted claim.

```sh
sangulum lang fmt < BUILD.sangulum
```

## Plan

`plan TARGET` prints the actions that build and test a target and everything that
it depends on. It reads the manifest, looks at the declared files and searches the project
for [undeclared sources](manifest.md#excluded-files). It runs nothing, writes nothing and needs neither
the Engine nor a state directory. Without `--json` it prints one action ID per line:

```console
$ sangulum plan compiler --project fixtures/diamond
compiler:test
core:build
core:test
parser:build
parser:test
compiler:build
```

With `--json` it prints the complete actions in the same order. This is the
response to `plan parser`, wrapped here and without its two actions of `core`:

```console
$ sangulum plan parser --project fixtures/diamond --json
```

```json
{
  "schema_version": 1,
  "operation": "plan",
  "ok": true,
  "target": "parser",
  "manifests": ["BUILD.sangulum"],
  "actions": [
    {
      "id": "parser:build",
      "target": "parser",
      "kind": "build",
      "needs": ["core:build", "core:test"],
      "inputs": [
        "package.blood",
        "package.lock",
        "src/core.blood",
        "src/parser.blood"
      ],
      "outputs": ["build/parser"],
      "command": [
        "blood",
        "--frozen",
        "build",
        "diamond.parser.main",
        "--dev",
        "-o",
        "build/parser"
      ]
    },
    {
      "id": "parser:test",
      "target": "parser",
      "kind": "test",
      "needs": [],
      "inputs": [
        "package.blood",
        "package.lock",
        "src/core.blood",
        "src/parser.blood"
      ],
      "outputs": [],
      "command": ["blood", "--frozen", "test", "src/parser.blood"]
    }
  ]
}
```

| Field     | Meaning                                                                              |
| --------- | ------------------------------------------------------------------------------------ |
| `id`      | `TARGET:build` or `TARGET:test`. A target has one or both actions.                  |
| `target`  | The target that the action belongs to.                                               |
| `kind`    | `build` or `test`.                                                                   |
| `needs`   | The IDs of the actions that must succeed first.                                      |
| `inputs`  | Files selected by the rule for this action from the target and all its dependencies. |
| `outputs` | The files that the command writes. Empty for a test or a source check.               |
| `command` | The program and its arguments, one entry each. Run it without a shell.               |
| `native`  | What the command uses from [C](manifest.md#native-code). Absent if the target declares nothing. |

A build or a standalone test needs every action of each direct dependency.
An attached test can run independently. It compiles the sources in its
`inputs` itself and can still produce evidence when another action fails.

An action comes after everything that it needs. Whenever several could come next,
the one with the smallest ID does. `needs`, `inputs` and `outputs` are sorted too.
All sorting compares bytes, so `a-b:build` comes before `a:build`. Paths are relative
to the project. The same manifest therefore gives the same output, byte for byte, in
every directory and in whichever order it declares its targets.

To run an action by hand, copy its `inputs` to an empty directory and run its `command`
there with the rule's tool settings. Keep the actions separate. For example,
the Go build omits test files and a Blood test in a larger workspace could
pick up tests from another target.

### Errors of a plan

The whole manifest and the files of the project are checked first, in the order of this
table. A fault in any target fails the plan of every other target as well.

| Error code           | Cause                                                                                                     |
| -------------------- | --------------------------------------------------------------------------------------------------------- |
| `invalid_manifest`   | The [manifest](manifest.md#errors) is unreadable or malformed.                                                       |
| `missing_dependency` | A target depends on one that does not exist.                                                              |
| `cycle`              | Targets depend on each other in a circle, or one depends on itself.                                       |
| `output_collision`   | Two outputs are equal, or one lies below the other.                                                       |
| `invalid_manifest`   | A declared input is missing, cannot be read, is not a regular file or is reached through a symbolic link. |
| `undeclared_source`  | A [source file](manifest.md#excluded-files) that counts is neither an input of a target nor excluded, or a target of a [workspace](manifest.md#blood-workspaces) lacks `workspace.blood` or an existing `package.lock`. |
| `unknown_target`     | The manifest does not have the requested target.                                                          |

The message names the targets. An arrow leads from a target to its dependency. The
projects in [`fixtures/invalid`](../fixtures/invalid) have one fault each:

```console
$ sangulum plan first --project fixtures/invalid/cycle
error: cycle: dependencies form a cycle: first -> second -> first
$ sangulum plan first --project fixtures/invalid/missing_dependency
error: missing_dependency: target `first` depends on `absent`, but the manifest has no such target
$ sangulum plan first --project fixtures/invalid/output_collision
error: output_collision: output `build/program` of target `first` collides with output `build/program` of target `second`
```

## Affected

`affected` tells which targets an edit can change. Name each changed path with its own
`--changed`. A target is affected if one of its own `inputs` changed or if it depends on
an affected target. The operation only reads the manifest. It runs nothing, writes
nothing and needs neither the Engine nor a state directory. Without `--json` it prints
one affected target per line and then the paths that no target declares:

```console
$ sangulum affected --changed src/parser.blood --changed README.md --project fixtures/diamond
compiler
parser
undeclared: README.md
$ sangulum affected --changed src/core.blood --project fixtures/diamond
compiler
core
formatter
parser
```

A changed [file list](manifest.md#tests-and-file-lists) affects every target that names it, because Build
does not know what it said before.

With `--json` it prints one object. If no changed path touches a declared input or list, as in
the second call, `targets` is empty and `reason` says so:

```console
$ sangulum affected --changed src/parser.blood --changed README.md --project fixtures/diamond --json
{"schema_version":1,"operation":"affected","ok":true,"targets":["compiler","parser"],"undeclared":["README.md"],"reason":"input_changed"}
$ sangulum affected --changed README.md --project fixtures/diamond --json
{"schema_version":1,"operation":"affected","ok":true,"targets":[],"undeclared":["README.md"],"reason":"no_declared_input"}
```

| Field        | Meaning                                                                       |
| ------------ | ----------------------------------------------------------------------------- |
| `targets`    | The names of all affected targets.                                            |
| `undeclared` | The changed paths that touch no input or list of any target, relative to the project. |
| `reason`     | `input_changed` if any target is affected, otherwise `no_declared_input`.     |

Both lists are sorted bytewise and have no duplicates. The order, repetition and
spelling of the changed paths do not change the output.

### Undeclared paths

**`undeclared` means unknown, not harmless.** Build knows only what the manifest
declares. The path can be documentation, but also a source that somebody forgot to
declare. Two examples show why an undeclared file may still matter.

- `BUILD.sangulum`. The answer comes from the manifest as it is now. It does not
  say what the edit of the manifest itself changed.
- `workspace.blood`, which Blood reads if it stands beside `package.blood`.

### Changed paths

A changed path is relative to the project, not to the current directory. It is only a
name. Build compares it with the declared inputs and never looks for the file, so
these edits work like any other:

- **Deleted file:** name its old path. The targets that declare it are affected, even
  though `plan` refuses the manifest until the input is back or no longer declared.
- **Renamed file:** name the old and the new path. The new one is undeclared until a
  target lists it.
- **Directory:** stands for everything below it. `src` touches all inputs in `src/`.
  A path below an input touches that input too, because a directory took its place.

```console
$ sangulum affected --changed src/parser.blood --changed src/scanner.blood --project fixtures/diamond
compiler
parser
undeclared: src/scanner.blood
```

`./src//core.blood`, `src/core.blood/` and `lib/../src/core.blood` all mean
`src/core.blood`. Build folds `..` in the text and does not follow links. An absolute
path must lie in the project directory and is reported relative to it. If the project is
reached through a link, relative paths are the safe choice: an absolute one has to start
with the real path of the project or with the absolute path given to `--project`. Write
`./-name` for a name that starts with `-`.

In a Git checkout, run this with Bash or Zsh in the project directory. It passes on every
file that differs from the last commit and every new file that Git does not ignore:

```bash
changed=()
while IFS= read -r -d '' file; do
  changed+=(--changed "./$file")
done < <(
  git diff HEAD --name-only --no-renames --relative -z
  git ls-files --others --exclude-standard -z
)
sangulum affected "${changed[@]}"
```

`-z` keeps names as they are. Without it Git writes `src/pärser.blood` as
`"src/p\303\244rser.blood"`, which no target declares. Without `--no-renames` it leaves
out the old path of a renamed file. If nothing changed, there is no `--changed` and the
call is a `usage` error.

### Errors of affected

| Error code                                        | Cause                                                                                                                |
| ------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| `usage`                                           | There is no `--changed` or one without a path. A path is empty, is the project directory itself or is outside of it. |
| `invalid_manifest`                                | The [manifest](manifest.md#errors) is unreadable or malformed.                                                                  |
| `missing_dependency`, `cycle`, `output_collision` | The graph has a fault, as for a [plan](#errors-of-a-plan).                                                           |

The whole manifest is checked, but not whether its inputs exist. One wrong path fails
the request, even if the others are right:

```console
$ sangulum affected --changed src/core.blood --changed ../notes.md --project fixtures/diamond
error: usage: changed path `../notes.md` is outside the project directory
```

`engine`, `plan` and `verify` refuse `--changed` with the code `usage`.

## Explain

`explain TARGET` tells why an edit affects one target or leaves it alone. For a parser
edit it identifies the changed input, the dependency path to `compiler`, and why the
independent `formatter` stayed untouched. It takes the same
[changed paths](#changed-paths) as `affected` and, like it, only reads the manifest.
Without `--json` it answers in one or two lines and then lists the
[undeclared paths](#undeclared-paths):

```console
$ sangulum explain compiler --changed src/parser.blood --changed README.md --project fixtures/diamond
compiler is affected by changes to inputs of parser: src/parser.blood
path from the edit: parser, compiler
undeclared: README.md
$ sangulum explain parser --changed src/parser.blood --project fixtures/diamond
parser is affected by changes to its own inputs: src/parser.blood
$ sangulum explain formatter --changed src/parser.blood --project fixtures/diamond
formatter is not affected: no declared input of it or of its dependencies changed
```

With `--json` it prints one object:

```console
$ sangulum explain compiler --changed src/parser.blood --changed README.md --project fixtures/diamond --json
{"schema_version":1,"operation":"explain","ok":true,"target":"compiler","affected":true,"path":["parser","compiler"],"reason":"dependency_changed","changed":["src/parser.blood"],"undeclared":["README.md"]}
$ sangulum explain formatter --changed src/parser.blood --project fixtures/diamond --json
{"schema_version":1,"operation":"explain","ok":true,"target":"formatter","affected":false,"path":[],"reason":"independent_target","changed":[],"undeclared":[]}
```

| Field        | Meaning                                                                                                                                                                                                         |
| ------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `target`     | The target that you asked for.                                                                                                                                                                                  |
| `affected`   | `true` if the edit affects the target.                                                                                                                                                                          |
| `path`       | The names of the targets through which the edit reaches it. The first one owns a changed input, each other one depends on the one before it, and the last one is `target`. Empty if the target is not affected. |
| `reason`     | Why the target is affected or not, see below.                                                                                                                                                                   |
| `changed`    | The changed paths that touch an input of the first target in `path`, sorted bytewise. A directory is named as such, not by its files. Empty if the target is not affected.                                      |
| `undeclared` | The changed paths that touch no input of any target, as in `affected`.                                                                                                                                          |

| `reason`             | Meaning                                                                                              |
| -------------------- | ---------------------------------------------------------------------------------------------------- |
| `input_changed`      | One of the target's own inputs changed. `path` is only the target, even if a dependency changed too. |
| `dependency_changed` | No input of its own changed, but one of a target that it depends on, directly or through others.     |
| `independent_target` | Neither changed. An undeclared path can still matter, because Build does not know who reads it.      |

An edit can reach a target in several ways. `path` is the shortest one. Among equally
short ones it is the one with the smaller name where they first differ, compared bytewise
from the edited target on. The number and names of the changed paths do not matter for
this choice.

`changed` covers only the first target of `path`. Taking these edits back does not prove
that the target is unaffected, because another edited target can still reach it in another
way. A changed path that touches only such other targets is neither in `changed` nor in
`undeclared`. Use `affected` to see all affected targets.

Text output separates several changed paths with a comma. It writes a path that contains a
comma or a double quote as a JSON string, for example `"src/a, b.blood"`.

As with `affected`, the output does not depend on the order, repetition and spelling of
the changed paths or on the current directory.

The [errors of `affected`](#errors-of-affected) apply here too. A missing `TARGET` is a
`usage` error, and one that is not in the manifest has the code `unknown_target`:

```console
$ sangulum explain scanner --changed src/parser.blood --project fixtures/diamond
error: unknown_target: the manifest has no target `scanner`
```

## Verify

`verify TARGET` runs the [plan](#plan) for a trusted project in a Git checkout
with at least one commit. Each command runs in a fresh Engine workspace containing
its declared inputs, including local edits captured at the start of the run.

The [installed package](#installation) brings all tools. Otherwise the Engine needs Git, `tar`,
coreutils and `find` on the `PATH` of the process that starts Sangulum Build, and each language in the
selected plan needs its own tool settings. A Go-only request works without Blood and Clang.

| Variable                      | Value                                                                                                    |
| ----------------------------- | -------------------------------------------------------------------------------------------------------- |
| `SANGULUM_ENGINE`             | Optional absolute path of the [Engine](#engine), which is otherwise beside `sangulum` or on `PATH`       |
| `BLOOD_CC`                    | Absolute path to Clang for Blood                                                                         |
| `SANGULUM_BLOOD_V1_PATH`      | Colon-separated absolute directories for Blood, Clang, Bash, Git and standard Unix tools including `env` |
| `SANGULUM_GO_V1_PATH`         | Colon-separated absolute directories for Go and `env`                                                    |
| `SANGULUM_JAVA_V1_PATH`       | Colon-separated absolute directories for `java` and `javac` of a JDK, version 17 or later                |
| `SANGULUM_RUST_V1_PATH`       | Like this for `cargo` and `rustc`, not the ones of `rustup`, and for `find`, `xargs`, `grep` and `sed`   |
| `SANGULUM_C_V1_PATH`          | For C, C++, Java, Rust and `native`, directories with `sh`, `env`, `ar`, coreutils and `setpriv`         |
| `SANGULUM_CC`                 | For C, C++, Rust and Go with `c`, absolute path to the C compiler driver                                 |
| `SANGULUM_CXX`                | For C++, absolute path to the C++ compiler driver                                                        |
| `SANGULUM_SQLITE3_INCLUDE`    | For `sqlite3`, absolute directory containing `sqlite3.h`                                                 |
| `SANGULUM_SQLITE3_LIB`        | For `sqlite3`, absolute directory containing `libsqlite3.so`                                             |
| `SANGULUM_BUILD_HOME`         | Absolute path of a private directory outside the project, its Git checkout and Git metadata. Without it, `sangulum-build` in `XDG_STATE_HOME`, else in `.local/state` below `HOME`. A relative `XDG_STATE_HOME` or `HOME` does not count |
| `SANGULUM_BUILD_CPUS`         | Number of CPUs to plan for, from 1 to 1024. Without it, those the process may use, or 4 if unknown       |

The package `default` and the [development shell](../flake.nix) set the variables of all languages. In
the package, `sangulum` finds the Engine beside itself, while the shell sets `SANGULUM_ENGINE`. Neither
sets the last two.
In a shell of your own, note that Blood takes the newest versioned linker it finds, such as
`ld.lld-18` in `/usr/bin`. Clang from Nix cannot use that one, so put the matching
`ld.lld-23` on `SANGULUM_BLOOD_V1_PATH`.

Run `sangulum engine` to check the backend. Then run
`sangulum verify TARGET --project DIR` with your target and project.

Each action is reported as `executed`, `reused`, `joined`, `failed` or `skipped`. A failed action
blocks actions that depend on it. If a command fails, the result includes the
action report and the error `check_failed`. A successful test command must also
prove that the tests ran afresh or verification stops with `tests_unproved`.

On success, the report includes the relative path and SHA-256 hash of each
build output. Build leaves the project checkout untouched.

If all actions pass but the workspace cannot be removed, `verify` exits with
status 1 and reports `cleanup_failed` without publishing artifact hashes.
If a command already failed, `check_failed` and the action report take
precedence. In both cases stderr identifies the remaining run. A later
request retries cleanup for idle runs that Build can still identify as its own.

### Keeping executables

Use `--keep-outputs NAME` once with `verify` to keep every declared build
output at its reported relative path under `$SANGULUM_BUILD_HOME/outputs/NAME`.
For example, the following commands print the report and then `push 41`.

```sh
sangulum verify compiler --project fixtures/diamond --keep-outputs demo &&
  "$SANGULUM_BUILD_HOME/outputs/demo/build/compiler" 41
```

Choose a new name of 1 to 64 ASCII letters, digits, dots, underscores or
hyphens, starting with a letter or digit. If the plan has no outputs, no directory is created. For plans with
outputs, existing names cause a `usage` error. Build publishes the directory only after all checks and workspace
cleanup succeed. A copy or publication error reports `output_failed`.
A forced stop can leave a hidden `.pending-*` directory. Only remove it
once all requests have stopped.

Each output is an independent, writable copy, even on a cache hit. Programs
have execute permission. Archives are private data files without execute permission.
The copies stay until you remove them and are outside the object budget.
Without this option, only the report is guaranteed. To obtain an evicted
output, verify the same inputs again with a fresh name.

### Verify JSON

`verify --json` returns the target and the ordered `actions` from [plan](#plan)
on success or `check_failed`. Each action adds the following fields.

| Field       | Meaning                                                                                                                                           |
| ----------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| `decision`  | `executed`, `reused`, `joined`, `failed` or `skipped`.                                                                                            |
| `reason`    | The stable reason code described below.                                                                                                           |
| `exit_code` | Command status, or `null` if reused, joined or skipped.                                                                                           |
| `tests`     | Test actions include `executed`, `passed`, `failed` and `cached` counts, or `null` if no counts could be verified. Build actions omit this field. |

Only a successful request includes `artifacts`, sorted by `path`. Each entry
contains the relative output `path` and a lowercase hexadecimal `sha256`.

| Reason                                                                                                                                       | Meaning                                                                                       |
| -------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------- |
| `cache_hit`                                                                                                                                  | The record matched and the object passed its integrity check.                                 |
| `shared_build`                                                                                                                               | Another request provided a verified build after the initial miss.                             |
| `not_indexed`                                                                                                                                | No previous record was found for this build ID.                                               |
| `version_changed`, `inputs_changed`, `dependencies_changed`, `tools_changed`, `arguments_changed`, `platform_changed`, `environment_changed` | The first differing part of the build fingerprint, in comparison order.                       |
| `unverified_recipe`, `unsupported_inputs`                                                                                                    | Tool or dependency evidence was incomplete, or the package falls outside the supported shape. |
| `invalid_index`, `object_unavailable`                                                                                                        | The record was invalid or the stored bytes were absent or invalid.                            |
| `cache_unavailable`, `not_stored`                                                                                                            | The lookup failed, or the fresh output could not be retained.                                 |
| `source_check`                                                                                                                               | Blood checked a source library without producing a file.                                     |
| `tests_always_run`                                                                                                                           | The test command completed and proved fresh execution.                                        |
| `command_failed`, `need_failed`                                                                                                              | The command failed, or a failed prerequisite prevented the action.                             |

## Error codes

If a command of Build fails, `--json` prints an object with `ok` as `false` and the error. Without it, the same code
and message go to stderr. Commands behind [`engine`](#engine) and [`lang`](#lang) answer with errors and exit statuses
of their own programs. Here they only appear if these programs cannot start.

```console
$ sangulum explain scanner --changed src/parser.blood --project fixtures/diamond --json
{"schema_version":1,"operation":"explain","ok":false,"error":{"code":"unknown_target","message":"the manifest has no target `scanner`"}}
```

Decide by the code. The message is for people and can change between versions. The exit status is 2 for
`usage`, 128 plus the signal for `interrupted` and 1 for all others. A failed start of `lang` always gives 2.
If stdout cannot take the object, for example on a full disk, the status is 1 for a wrong call as well.

| Code | What to do |
| --- | --- |
| `usage` | Correct the command, an option or a variable as the message says. |
| `invalid_manifest`, `missing_dependency`, `cycle`, `output_collision` | Correct the [manifest](manifest.md#errors) at the place that the message names. See also the [errors of a plan](#errors-of-a-plan). |
| `undeclared_source` | Follow the hint for each file, which names a target or a rule that can take it, or what to correct first. [Exclude](manifest.md#excluded-files) a file only if no target should use it. |
| `unknown_target` | Take a target that the manifest has. |
| `check_failed` | Read the first action that failed and its output on stderr. The object also has the [report](#verify-json). |
| `tests_unproved` | The test command ended well, but its report does not prove that every test ran afresh. The message names what is missing, for example any test in a file with the word [`test`](manifest.md#tests-and-file-lists). |
| `output_failed` | Free the place or take another name for [`--keep-outputs`](#keeping-executables). |
| `cleanup_failed` | The workspace of a run could not be removed. The message names it. If it says that a later request removes it, there is nothing to do. Otherwise look at the directory yourself. |
| `engine_unavailable`, `engine_invalid_response`, `engine_unsupported` | Install the [Engine](#engine) that belongs to this version. |
| `tool_unavailable` | Install [`sangulum-lang`](#lang) beside `sangulum`. |
| `interrupted` | The request was stopped by a signal. Repeat it. |
| `invalid_plan` | Build contradicts itself. Please [report](https://github.com/timfewi/sangulum.build/issues) this. |

The commands of [`lang`](#lang) have [codes of their own](language/README.md#exit-codes).
