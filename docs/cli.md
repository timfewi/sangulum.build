# Sangulum Build CLI

Run the examples from the repository root after [building the CLI](../README.md#getting-started).

```text
Sangulum Build 0.0.12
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
another Go. Tools on `PATH` come before those of the package.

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

## Manifest

A project describes its targets in `BUILD.sangulum` in its root directory. A
target is a result that you can ask for by name, as in [`plan parser`](#plan).

The [diamond fixture](../fixtures/diamond) is a small Blood project with four
targets. This is its manifest without `formatter` and `compiler`, which look like
`parser`:

```text
target core {
    rule "blood-program"
    entry "diamond.core.main"
    inputs ["package.blood", "package.lock", test "src/core.blood"]
    outputs ["build/core"]
    needs []
}

target parser {
    rule "blood-program"
    entry "diamond.parser.main"
    inputs ["package.blood", "package.lock", test "src/parser.blood"]
    outputs ["build/parser"]
    needs [core]
}
```

A file holds one or more targets. Each field can appear at most once.

| Field     | Value |
| --------- | ----- |
| `rule`    | A [language](#languages), `blood`, `c`, `cpp` or `go`, followed by `-program`, `-library` or `-test`. |
| `profile` | Optional `dev` or `release` for a [build](#profile) with an output, except in Go. |
| `native`  | Optional. What the target uses from C, `c` and `sqlite3`. See [native code](#native-code). |
| `entry`   | A Blood main function, the C or C++ source with `main` or a local Go package. Omit for standalone tests and for libraries, except in Go. |
| `inputs`  | The target's own files, including package files. [`test`](#tests-and-file-lists) stands before a file whose tests the target runs. |
| `outputs` | One executable for a program, one archive for a library, which only Go requires. Omit or use `[]` for tests. |
| `needs`   | Direct dependencies, possibly `[]`. |

The order of targets, fields and list entries has no meaning. No list may name the
same entry twice. Beside the targets the file can hold one list of
[excluded files](#excluded-files).

The manifest of [Sangulum Build itself](../BUILD.sangulum) is a larger example.

### Tests and file lists

An entry of `inputs` is one of these:

| Entry | Meaning |
| ----- | ------- |
| `"src/queue.blood"` | A file that the commands of the target can read. |
| `test "src/queue_tests.blood"` | The same, and the target runs its tests. A program and a test target need at least one. |
| `list "src/queue.files"` | Every file that this list names. |

A list is a file of its own, whose name ends with `.files`. It keeps the names of the sources
beside the sources, so that a change in one directory touches neither the manifest nor the list of
another directory. A list for a large target can look like this:

```text
// src/store/store.files
source "store.blood"
test "store_tests.blood"
// Prepared answers for the tests.
source "testdata/answers.json"
```

- Each entry has the word `source` or `test` before a path. **The path starts at the directory of
  the list.** It must stay below it, so `../` is an error.
- `source` before a file that looks like a test says that no test of this file runs. Go runs
  every `*_test.go` file of a package and needs `test` there.
- The word `list` works only in the manifest, so a list never includes another one. It can declare such a
  file with `source` as plain data. There are no patterns. A list without an entry is an error.
- Line breaks have no meaning, as in the manifest. `sangulum lang fmt` puts each entry on a line of its own.
- Several targets can name the same list. All targets together can have 250,000 inputs, whose
  paths have at most 64 MiB. One target gets every file once: a file or list that it names twice
  is an error, whose message has both places.
- A list belongs to the manifest. The commands do not see it, unless it is an input as well. It
  must exist and must not be a link. It cannot be an output or be excluded.

`plan` gives the same actions whether a file stands in the manifest or in a list. The field
`manifests` of `plan --json` names the manifest and all lists that were read for them.

### Syntax

- `rule`, `profile` and `entry` take a string, `needs` a list of bare target names and the other
  fields and `excluded` a list of strings. Only in `inputs` a string can have a word before it. A
  string follows the rules of JSON.
- Entries of a list are separated by commas. A comma may follow the last one.
- A comment starts with `//` and has a line of its own. It stands above a target, a
  field, `excluded`, an entry or a closing bracket. A comment behind code is an error,
  so it is always clear what a comment describes.
- White space has no meaning. There are no variables, conditions, patterns or commands.
- An entry of a file list ends without a comma. Comments work as in the manifest.

`sangulum lang fmt` reads a manifest or a file list on stdin and prints it in the standard layout. It
keeps every comment and the order of targets and entries, see the
[language guide](language/README.md).

### Languages

The fields, the graph, the checks for undeclared sources, the isolation of commands, the
proof of fresh tests and the reports are the same for every language. The languages differ
in these points:

| | Blood | C and C++ | Go |
| --- | --- | --- | --- |
| Files that every target declares | `package.blood` and `package.lock`, or `workspace.blood` | None | `go.mod` |
| `entry` of a program | A function such as `app.main` | A source such as `src/main.c` | A package such as `./cmd/app` |
| One test | A `test` block | A source with its own `main` | A `Test` function or subtest |
| Library without an output | Checks the sources | Compiles the sources | Not available |
| `profile` | `dev` and `release` | `dev` and `release` | Not available |
| Several packages per project | [Workspaces](#blood-workspaces) | Any number of libraries | Packages of one module |
| C sources | `native ["c"]` | Always | `native ["c"]` |
| SQLite | Not available | `native ["sqlite3"]` | `native ["c", "sqlite3"]` |
| [Reuse](#build-reuse) of builds | Single packages without C | Yes | Yes, also with C |
| Compiler cache across requests | Blood's object cache, without C | `ccache` | Go's cache, and `ccache` for C |

### Rule

A rule turns a target into fixed commands. The manifest cannot contain commands of
its own. For `blood-program`, list at least one `.blood` test source.
Package and workspace declarations cannot serve as tests. The commands
for `parser` are

```sh
blood --frozen build diamond.parser.main --dev -o build/parser
blood --frozen test src/parser.blood
```

`plan` lists these commands. [`verify`](#verify) runs each in a separate
workspace with its declared inputs and adds `--json` to the test command
to check the test report.

### Libraries and standalone tests

The [mixed example](../fixtures/libraries/BUILD.sangulum) has two programs that
share a Blood library and a separate test target for a Go package.

```sangulum
target calc {
    rule "go-library"
    entry "./calc"
    inputs ["go.mod", "calc/calc.go"]
    outputs ["build/calc.a"]
    needs []
}

target calc-tests {
    rule "go-test"
    inputs ["go.mod", test "calc/calc_test.go"]
    needs [calc]
}
```

```sh
sangulum plan suite --project fixtures/libraries
sangulum verify calc-tests --project fixtures/libraries --json
```

- A `blood-library` without an output runs `blood --frozen check` once per
  request, even with multiple consumers. For a static archive, declare one
  output, export symbols with `@export` and grant them in `package.blood`.
  Build uses `blood --frozen build --dev --emit staticlib -o PATH`.
- `go-library` selects a local, non-main package with
  `entry` and builds an archive using `-buildmode=archive`.
- `c-library` and `cpp-library` compile their sources and write an archive
  if they declare an output.
- The rules ending with `-test` run just a test action. Each
  declares its package or module files and the selected test sources.
  A test reads the sources of its ordinary dependencies. Depending on
  a standalone test waits for its verdict without importing its private files.
  All selected tests run afresh, including tests attached to a library.

Consumers compile the declared sources with their own tools. The archive is
a separately usable result. Build does not inject it into a linker command.

### Profile

Programs and archives in Blood, C and C++ accept profiles. `profile "release"` replaces `--dev` with `--release`
in the build command of Blood, and `-O1` with `-O2 -DNDEBUG` in the one of C and C++. Blood itself builds for release if it gets neither. The test
command stays the same. The profile is part of the command, so a build of one profile
is never reused for the other.

### Blood workspaces

A project with several Blood packages declares its `workspace.blood` instead of
`package.blood` and `package.lock` in the project directory. The
[workspace fixture](../fixtures/workspace) has a program, a library and a binding to C:

```text
target initials {
    rule "blood-program"
    profile "release"
    entry "app.main"
    inputs [
        "workspace.blood",
        "app/package.blood",
        "app/src/main.blood",
        "letters/package.blood",
        "letters/src/letters.blood",
        "words/package.blood",
        "words/src/words.blood",
        test "words/src/words_tests.blood",
    ]
    outputs ["build/initials"]
    needs []
}
```

- Declare the files of **every** member, also of those that the program does not use. Blood
  loads the whole workspace for each command and refuses it if a member is missing or
  has no sources. This applies to library and test targets too.
- `test` stands before files, not packages. `blood test words` in a checkout corresponds to all
  test files of `words`. They can come from several members.
- Declare the `package.lock` beside `workspace.blood` if there is one. Blood reads it as soon
  as it exists. The lock of a member has no effect.
- `ffi` and `allow_ffi` work as in any Blood build. Declare every C source, header and
  library in the project that a member names. With [`native ["c"]`](#native-code) the search
  finds forgotten C sources and headers.
- If any target declares `workspace.blood`, all Blood targets must.
- `verify` builds a workspace afresh every time. The [reuse](#build-reuse) of builds does
  not cover it.

A member can lie in a Git submodule. Build reads its files from the working tree like all
others, including edits that nobody committed. It does not compare them with the commit that
the project pins. Without `git submodule update --init` the inputs do not exist and `plan`
says so. An update that adds or removes a source is refused until the manifest follows.

### Go programs

The [Go example](../examples/hello-go) declares a single main package.

```text
target hello {
    rule "go-program"
    entry "."
    inputs ["go.mod", "main.go", test "main_test.go"]
    outputs ["build/hello"]
    needs []
}
```

```sh
go build -mod=vendor -trimpath -buildvcs=false -buildmode=exe -o build/hello .
go test -mod=vendor -trimpath -buildvcs=false -count=1 -json .
```

- Put `go.mod` in the project root and include it in each Go target.
  Use `.` or a literal local package such as `./cmd/server` for `entry`.
  Include a non-test Go source in that directory. Package patterns,
  import paths and individual files cannot serve as the entry point.
- List the files of local packages, embedded data and any vendored sources
  the commands need. Include `go.sum` and `vendor/modules.txt` when used.
  The rule uses the local SDK with workspace discovery and module downloads
  disabled, and without C unless the target declares [`native`](#native-code).
  It cannot fetch missing dependencies.
- List every owned `*_test.go` file with the word `test`. The build
  omits these files. The test action includes the selected target's test
  files and runs their package directories once each, sorted by path. Keep
  embedded resources separate from test sources.
- Go selects runnable tests according to its build constraints. The
  [test command](https://pkg.go.dev/cmd/go#hdr-Test_packages) disables
  verdict caching with `-count=1`. Build checks the
  [JSON events](https://pkg.go.dev/cmd/test2json) for complete, dated
  runs and verdicts, including subtests. At least one test must run per
  selected package. Skips, cached results and missing verdicts cannot prove
  success. The counts describe named runs, including subtests.

### C and C++ programs

The [C example](../examples/hello-c) has a library and a program that uses it. The
[C++ example](../examples/hello-cpp) is a single program.

```sangulum
target greeting {
    rule "c-library"
    inputs ["include/greeting.h", "src/greeting.c"]
    needs []
}

target hello {
    rule "c-program"
    entry "src/main.c"
    inputs [test "src/greeting_test.c", "src/main.c"]
    outputs ["build/hello"]
    needs [greeting]
}
```

- Programs and tests are compiled from the sources of the target and of the C and C++
  libraries in `needs`, also of those that these libraries need. A library compiles only its
  own sources. With `outputs` it puts them into an archive, otherwise it only checks them.
- Programs and tests in `needs` only have to succeed. A `cpp-*` target can contain and use C.
  A `c-*` target cannot link a `cpp-library`.
- `entry` is the source with `main`. The tests of the target leave it out.
- Each source marked `test` becomes a program of its own with a `main`, linked with all
  other sources. The test passes if it ends with status 0. It starts in the
  project directory. What it prints goes to the diagnostics.
- `#include` finds headers beside the source, below the project directory and below every
  directory called `include` that holds an input of the target or its libraries. Declare
  every header. A target that needs only headers lists them itself, for example through a
  shared [file list](#tests-and-file-lists).
- C is compiled as C17 and C++ as C++20, with `-O1` or in a [release](#profile) with
  `-O2 -DNDEBUG`. Programs link the math library and, with `native ["sqlite3"]`, SQLite.
  There are no other options.

A plan names the commands of both languages `sangulum-c`, followed by the rule, what to do, the
output, the options, the sources and the tests.

```sh
sangulum-c c-program program build/hello -O1 -I. -Iinclude -- src/greeting.c src/main.c --
sangulum-c c-program test '' -O1 -I. -Iinclude -- src/greeting.c -- src/greeting_test.c
```

The name stands for a [fixed shell script](../src/rules/c.blood) that `verify` passes to `sh`. It compiles
the sources side by side. If one of them fails, it still compiles the others, prints all errors and
stops. Otherwise it links and runs the tests one after the other. The compilers are the ones in
`SANGULUM_CC` and `SANGULUM_CXX`. Clang and GCC work.
The rules for [native code](#native-code) apply to C and C++ as well.

### Native code

`native` lists what a target uses from C. It works with programs, libraries and tests.
Everything else about the rule of the language still applies.

| Entry | Effect |
| --- | --- |
| `c` | The target may compile C. Undeclared C sources and headers are reported. Its outputs may not be named like the C files below. |
| `sqlite3` | Also links the SQLite library of the system. It needs `c`. |

Targets in C and C++ always work as with `c` and do not list it.

If all tools and libraries lie on immutable Nix store paths, the compiler and the tests of
such a target cannot [read other files of the host](#build-reuse). With any other path
their reads are not restricted, and no build is reused.

In Blood and Go the endings of C files are `.c`, `.cc`, `.cpp`, `.cxx`, `.m`, `.h`, `.hh`,
`.hpp`, `.hxx`, `.f`, `.F`, `.for`, `.f90`, `.s`, `.S` and `.sx`. A target in C knows `.c` and `.h`, one in
C++ also `.cc`, `.cpp`, `.cxx`, `.hh`, `.hpp` and `.hxx`. A file with one of these endings that
no target declares is reported. No part of an output path of any target with C may
have one of the endings of the first list, `.syso`, `.swig`, `.swigcxx`, `.gch`, `.pch`, `.o`, `.a`, `.so` or a
version of it such as `.so.1.2`. Only the archive of a library ends with `.a`. The list is
closed. Build does not look for other files that C code includes.

A Blood package names its C sources in the `ffi` field of `package.blood`. The compiler is
the one in `BLOOD_CC`. Blood also compiles them without the entry `c`, but then forgotten
C files are not reported and reads are not restricted.
Blood does not record where a system library lies. Its programs would not find SQLite, so
the rule refuses `sqlite3`.

Go compiles the C sources beside its own files and those that they include. The
[example](../examples/hello-sqlite/BUILD.sangulum) declares the header
and the file read by `//go:embed` alongside its Go sources.

```text
target hello {
    rule "go-program"
    native ["c", "sqlite3"]
    entry "."
    inputs ["go.mod", "include/name.h", "main.go", test "main_test.go", "message.txt"]
    outputs ["build/hello"]
    needs []
}
```

Execution sets `CGO_ENABLED=1` and uses the compiler in `SANGULUM_CC`. With `sqlite3`
both planned commands include `-tags=libsqlite3`, and execution supplies the SQLite
include directory, library directory, runtime search path and `-lsqlite3`.
The development shell uses Clang. A compatible GCC driver can also be
selected with `export SANGULUM_CC="$(command -v gcc)"` when GCC is
available. Ambient `CC`, `CGO_*`, `NIX_LDFLAGS` and
`GOFLAGS` are ignored. Keep project-specific C and linker directives in
declared sources. Declare all native sources, included headers, archives,
embedded resources and vendored files that the build or tests read.

### Inputs and dependencies

`inputs` lists only what the target owns. Files of another target are reached by
naming that target in `needs`. The rule selects each action's files from
the target's inputs and those of all its dependencies. A dependency can
use another language. Its build and tests must succeed before the dependent
build starts. The workspace receives source files only. Linking a program
against another target's output is outside this contract.

In the Blood example, `compiler` depends on `parser` and `parser` on `core`,
so `compiler` reads these files:

```text
package.blood  package.lock  src/compiler.blood  src/core.blood  src/parser.blood
```

`src/formatter.blood` is not among them. In a directory with only these files, an
edit of it cannot affect `compiler`. In a full checkout it can: Blood loads every
file of a package, so a syntax error in `src/formatter.blood` also breaks the build
and the test of `compiler`.

Declare every file that a command reads. Nothing is added for you, and there are no
patterns such as `src/*.blood`. Build reports a [forgotten source](#excluded-files), but
no other undeclared file.

Outside of a [workspace](#blood-workspaces) every Blood target lists `package.blood` and
`package.lock` of the project directory, because every Blood command reads them. Blood needs the first one. It also runs
without the second one, but reads it as soon as it exists and fails if it is
malformed. A lock that is not listed would change results unnoticed. A project
without packages has the lock `Lock { deps: [] }`.

### Excluded files

A command never sees an undeclared file. A forgotten test would simply not run, and
everything else could still succeed. `plan` and `verify` therefore compare the project
directory with the manifest and fail with `undeclared_source` if no target declares a
source file that counts by the rules below:

```text
BUILD.sangulum: declare these sources or list them in `excluded`, no command sees them: `broken_test.go` (add as `test` to `inputs` of `hello`)
```

The hint names every target that owns a source in the same directory, or
else the rule of the targets that can take the file. If a list lies in that directory or above it,
the hint has the line for the nearest one. A name like `*_test.go` or
`*_tests.blood` counts as a test. It is a guess that you should check. If no target can
declare the file as it is, such as a link, the hint says what to do first. The message
names at most 20 files. A Blood test that is in `inputs` without the word `test` does
not run and is not reported.

If no target should use a file, name it in `excluded` and say why. The list stands
outside of the targets, at most once:

```text
// Starts a database, so it runs by hand.
excluded [
    "store_manual_test.go",
    "tools",
]
```

- An entry is a file or a directory with everything below it, including files that are
  added later. It must not be an input, lie below one or hold one. It need not exist,
  so that it can name generated files.
- Blood rules check `.blood` files and Go rules check `.go` files. Targets with
  [`native ["c"]`](#native-code) also check what Go's build package hands to a C compiler:
  C (`.c`, `.h`), C++ (`.cc`, `.cpp`, `.cxx`, `.hh`, `.hpp`, `.hxx`), Objective-C (`.m`), Fortran
  (`.f`, `.F`, `.for`, `.f90`) and assembly (`.s`, `.S`, `.sx`). Only Go then checks `.syso`,
  `.swig` and `.swigcxx` files too.
  The search includes files that Git ignores. Declare linked libraries and embedded
  data explicitly, as the search cannot infer them from their names.
- Hidden directories are skipped. For Go this also holds for names that start with `.`
  or `_` and for directories called `testdata` or `vendor`.
- A directory with its own `BUILD.sangulum` is another project and is skipped. One with
  its own `go.mod` or `package.blood` is skipped for that language, even if a target
  declares files in it.
- In a [Blood workspace](#blood-workspaces), which is a project with a target that declares
  `workspace.blood`, neither a `package.blood` nor a `BUILD.sangulum` ends the search for
  Blood sources, because it could belong to a forgotten member. List packages and projects
  that are no members in `excluded`. As everywhere, Blood sources only count if the
  manifest has a Blood target.
- Links to directories are not followed. A linked source file counts. The search assumes
  that nobody replaces a directory while it runs.
- A directory that cannot be read is an error too, unless it is excluded. So is any
  name in a searched directory that is not valid UTF-8, because no manifest can spell it.
  Only names that the tools skip may be like that.

`affected` and `explain` only read the manifest. They report an excluded path as
[undeclared](#undeclared-paths).

### Names and paths

A target name has 1 to 64 ASCII letters, digits, `.`, `_` or `-` and starts with a
letter or digit.

Paths in the manifest are relative to the project directory, those in a
[file list](#tests-and-file-lists) to the directory of the list. They separate directories with `/`.
Absolute paths, `.` and `..`, empty parts as in `src//core.blood` or `src/`,
backslashes, control characters and a leading `-` are errors. In C and C++ targets, sources and
outputs cannot start with `@` either, because the compiler reads its options from such a file.

An output must not be the manifest, one of its lists or an input of any target. It also must not lie
below one of them, nor be a directory that holds one. Whole names count: `build/a`
and `build/ab` do not conflict.

### Files and links

`BUILD.sangulum`, its lists and every input must be regular files that can be opened for
reading. A missing or unreadable file, a directory and a special file such as a
device or a FIFO are mistakes. Build opens each input only to see that it can be
read and does not wait for it.

The manifest must not be a symbolic link, wherever the link leads. Neither may a list, an
input or a directory on its path below the project directory, because a link would
hide which file is really read. Build reports the link and does not look at its
destination. The project directory itself may be a link or be reached through links.

### Errors

The manifest is checked as a whole. One mistake in any target fails the request
with the code `invalid_manifest`, even if it asks for another target. The message
describes the first mistake found. A manifest that has more than 1 MiB together with its lists
is a mistake too. A mistake in the text starts with its file, line and column, the last two
counted from 1 in characters. Then follow the target, the field and the value. These are the messages
for a missing comma, a misspelled field, an absolute path, an output over a source, an
absent file, an absent list and a mistake in a list:

```text
BUILD.sangulum:12:29: target `parser`, field `inputs`: expected `,` or `]`, found `"`
BUILD.sangulum:12:5: target `parser`: unknown field `input`, allowed are rule, profile, native, entry, inputs, outputs, needs
BUILD.sangulum:12:51: target `parser`, field `inputs`: path `/src/parser.blood` is absolute, write it relative to the project
BUILD.sangulum:13:14: target `parser`, field `outputs`: `src/core.blood` overlaps the input `src/core.blood` of target `core`
BUILD.sangulum:12:51: target `parser`, field `inputs`: `src/parsr.blood` does not exist
BUILD.sangulum:12:29: target `parser`, field `inputs`: the list `src/parser.files` does not exist
src/parser.files:2:1: expected `source` or `test`, found `"`
```

A dependency on a target that does not exist, dependencies in a circle and
colliding outputs have [codes of their own](#errors-of-a-plan).

## Plan

`plan TARGET` prints the actions that build and test a target and everything that
it depends on. It reads the manifest, looks at the declared files and searches the project
for [undeclared sources](#excluded-files). It runs nothing, writes nothing and needs neither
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
| `native`  | What the command uses from [C](#native-code). Absent if the target declares nothing. |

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
| `invalid_manifest`   | The [manifest](#errors) is unreadable or malformed.                                                       |
| `missing_dependency` | A target depends on one that does not exist.                                                              |
| `cycle`              | Targets depend on each other in a circle, or one depends on itself.                                       |
| `output_collision`   | Two outputs are equal, or one lies below the other.                                                       |
| `invalid_manifest`   | A declared input is missing, cannot be read, is not a regular file or is reached through a symbolic link. |
| `undeclared_source`  | A [source file](#excluded-files) that counts is neither an input of a target nor excluded, or a target of a [workspace](#blood-workspaces) lacks `workspace.blood` or an existing `package.lock`. |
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

A changed [file list](#tests-and-file-lists) affects every target that names it, because Build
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
| `invalid_manifest`                                | The [manifest](#errors) is unreadable or malformed.                                                                  |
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
| `SANGULUM_C_V1_PATH`          | For C, C++ and `native`, directories with `sh`, `env`, `ar`, coreutils and util-linux `setpriv`          |
| `SANGULUM_CC`                 | For C, C++ and Go with `c`, absolute path to the C compiler driver                                       |
| `SANGULUM_CXX`                | For C++, absolute path to the C++ compiler driver                                                        |
| `SANGULUM_SQLITE3_INCLUDE`    | For `sqlite3`, absolute directory containing `sqlite3.h`                                                 |
| `SANGULUM_SQLITE3_LIB`        | For `sqlite3`, absolute directory containing `libsqlite3.so`                                             |
| `SANGULUM_BUILD_HOME`         | Absolute path of a private directory outside the project, its Git checkout and Git metadata. Without it, `sangulum-build` in `XDG_STATE_HOME`, else in `~/.local/state` |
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

### Incremental planning

`verify` remembers the last successful computation for each canonical project
directory and requested target. Use the same private state directory for
both requests, including when you start a new process.

```sh
export SANGULUM_BUILD_HOME="$(mktemp -d)"
sangulum verify compiler --project fixtures/diamond --stats
sangulum verify compiler --project fixtures/diamond --stats --json
```

Build reads and checks the current manifest and all declared paths. It
can reuse the file ordering and the exact topological action order after
validating their positions against the new graph. Rules still produce the
commands and select the files. A separate reverse index drives invalidation
and the ready queue. The index must match all current dependency edges.

Each selected file is captured and hashed again. Unchanged paths, bytes,
command, dependencies and identified tools allow reuse of the aggregate
input key. An edit invalidates its readers and propagates through build
dependencies. A missing declared file still fails validation. A rename
changes both names. A standalone test contributes its verdict as a gate
and keeps its inputs private. A test-only Go edit can leave a build
unchanged. Blood still compiles every staged source in its package.

State lives in `incremental/`, separately from `index/` and `objects/`.
Each record is versioned, bound to its project and target, checked for
integrity and limited to 16 MiB. Build writes a private file and renames
it after verification, cleanup and requested output publication succeed.
A concurrent writer may replace the latest snapshot. Missing, damaged,
incompatible or unavailable state falls back to fresh computation. A
failed write leaves the verification result intact. `plan`, `affected`
and `explain` need no state and write nothing.

`--stats` adds a text summary. With `--json` it adds a `stats` object
on success and `check_failed`. Without this option the response is unchanged.

| Field in `stats` | Meaning |
| --- | --- |
| `state`, `stored` | Read outcome (`missing`, `loaded`, `invalid`, `incompatible`, `unavailable`) and whether a valid snapshot was retained for this result. |
| `sources_reused`, `order_reused`, `changes.reverse_reused` | Validated file ordering, action ordering and reverse edges. |
| `changes.changed_files` | Count of new, changed and removed selected files. |
| `changes.invalidated`, `changes.reused`, `changes.removed` | Action IDs with recomputed keys, retained keys and actions that left the plan. |
| `planning_ns`, `invalidation_ns` | Time for validation, snapshot reading and expansion, then for comparison and key computation. File capture and Engine setup fall outside these timers. |
| `commands`, `peak_commands` | Started commands and maximum number in flight in this request. |
| `build_hits`, `build_misses` | Reused or joined artifacts and fresh build commands with declared outputs. |

A reused key can still lead to a build if its artifact is missing or damaged.
A test with a reused key still executes and must provide fresh evidence.

### Build reuse

Run the same command twice with one private `SANGULUM_BUILD_HOME`.

```sh
sangulum verify compiler --project fixtures/diamond
sangulum verify compiler --project fixtures/diamond
```

With eligible tools the second run reports `core:build: reused (cache_hit)`.
Every test still runs. Editing the parser rebuilds the parser and compiler.
The core and formatter remain reusable. Changing an undeclared README has
no effect on the staged files.

The Engine's shared recipe builds a committed package at its default entry
point. Build selects explicit entry points and includes working-tree edits,
so it checks its own local records. For Blood 0.0.26 the supported
single-package recipe covers [Diamond](../fixtures/diamond/package.blood)
and Sangulum itself. It requires the bundled standard library, an empty
lock, a fixed `src/` root and no dependencies or native link inputs. An
explicit default entry, standard host capabilities and an empty FFI symbol
list are supported. Data in sibling directories, including nested test
fixtures, contributes to the fingerprint, and so do sources and module files of
other languages that a dependency brings along. Workspaces, unrecognized package
fields, native declarations and unsupported directives trigger fresh builds.
Blood, Clang, env, the shell and all tool paths must come from the immutable
Nix store on Linux.

A Blood build that has to run again does not start from nothing. The compiler
keeps the objects of single modules in the private `blood-cache/` directory,
which all workspaces share, and only compiles what an edit affects. It checks
each object before it takes it over and removes the oldest ones above 1 GiB.
Tests compile faster in the same way, but all of them still run. With mutable
tools, or if the directory cannot be kept private, every command gets an empty
cache. So does a target with [`native`](#native-code), because the compiler
would have to list all directories above a shared one, which the read
restriction below does not allow.

To reuse the two CLI binaries during development, run the following in
`nix develop` at the repository root after `just build`.

```sh
export SANGULUM_BUILD_HOME="$(mktemp -d)"
sangulum verify sangulum-lang
sangulum verify sangulum-lang
```

The second request reports two `cache_hit` builds and executes both test
suites afresh. For the reproducibility check, `just build` continues to use
two independent state directories and compare the resulting bytes.

For Go, executable reuse requires Go and `env` on an immutable Nix store
path on Linux. Go sources, module files, embedded data and other files are eligible
inputs. Assembly (`.s`, `.S` and `.sx`), `.syso` objects and SWIG interfaces cause a fresh
invocation, because they can read files that no target declares or need a linker of
the host. A test-only edit leaves the Go build inputs unchanged.
Go manages its own compilation cache in the private `go-cache/` directory,
separate from the artifact budget. Mutable tools, one of these inputs or an
unavailable private cache directory give the command a temporary cache.

For Go with [`native`](#native-code), the executable key covers every staged path and byte,
the compiler and Go toolchain, the build tag and the exact compile and link
settings. With `sqlite3` it also covers the resolved header and shared library
in the immutable Nix store. Go's own cache lives in the private `cgo-cache/` directory, separate
from `go-cache/` and the object budget. An input digest in `CGO_CFLAGS` and in
the `-asmflags` of `GOFLAGS` also invalidates native compilation and Go assembly when a header
outside a package or a linked archive changes. The standard library stays cached.

A target in C or C++ is eligible if the shell, `env`, `ar`, the compilers and SQLite lie in the
immutable Nix store. Its key covers every staged path and byte, all these tools and the exact command. An
edit of a test leaves the program as it is.

The Nix shell includes the drivers `sangulum-cc` and `sangulum-cxx` that invoke `ccache` with
the selected compiler. Its private `ccache/` directory holds up to 512 MiB
of C and C++ objects across workspaces, so an edit of one source compiles only that one again. Preprocessing runs before each lookup so
changes in included files affect the result. Without the drivers, commands start
the selected compiler directly. An unavailable private cache falls back to
the fork's temporary directory. Unverified toolchains get fresh builds and
temporary compiler state.

On the pinned Linux toolchain, `setpriv` installs Landlock read restrictions
before any command of a target with `native` or in C or C++ runs. The compiler and
tests can read the staged workspace, the Nix store, their private temporary and cache
directories, `/dev/null` and `/dev/urandom`. Blood can also read its own mount table.
The content of a header elsewhere on the host cannot reach a build. A kernel that
refuses the restriction makes the command fail, and without `setpriv` it does not start.

The restriction judges where a file really lies and only covers its content. A compiler still notices
whether a file of the host exists, and can read it if it is a link into the Nix store. If a source names an
absolute path or a macro in `#include`, or anything but a plain relative path in `__has_include` or
`__has_embed`, or if it uses `#embed`, its commands always run again and use no shared cache. Build searches the
text for the usual spellings and does not run the preprocessor, so this helps but is no guarantee. Declare
such files and include them by a relative path to get reuse back. Use trusted projects only. Other effects
such as writes and network access are not restricted.

The `index/` directory keeps the latest record per build ID. A matching
record covers captured paths and bytes, dependency outputs, tools, arguments,
platform and the closed environment. Build reads and verifies the object
again before every hit. A missing or damaged entry causes a fresh build.
Objects in `objects/` share a 1 GiB limit. Least recently used entries can
be evicted between requests. Keep the entire state directory private.

### Measuring incremental work

One local Linux run used the pinned shell, a release CLI and a separate
state directory for each project. Every measurement started a new CLI
process. Times include test execution. The measurements are illustrative and depend on the machine.

| Target | Cold | Unchanged | After edit | Commands, cold / warm / edited | Build hits, cold / warm / edited |
| --- | ---: | ---: | ---: | --- | --- |
| Diamond `compiler` | 5.85 s | 2.72 s | 5.31 s | 6 / 3 / 5 | 0 / 3 / 1 |
| Go `hello` | 8.44 s | 0.26 s | 0.25 s | 2 / 1 / 1 | 0 / 1 / 1 |
| Go `hello` with SQLite | 8.96 s | 0.74 s | 2.21 s | 2 / 1 / 1 | 0 / 1 / 1 |

Use a disposable copy of each fixture in a Git repository with a commit.
Run `sangulum verify TARGET --project DIR --stats --json` twice, edit the copy
and repeat using the same state directory. For Diamond replace `Builds` by
`Parses` in the first comment of `src/parser.blood`. For both Go examples
append a comment to `main_test.go`. Compare the edited artifacts and fresh
test counters with a fourth request using a new state directory.

In this sample validation, state reading and expansion took 0.15–0.51 ms
per request. Small projects can spend longer reading a snapshot than
sorting from scratch. Use the separate timers and action counts to
distinguish that cost from compiler and test time.

### Local Ichnora benchmark

Pass a trusted local Ichnora checkout with its Go dependencies already
available in the local module cache. Run from the Sangulum Build checkout
after `just build` in the development shell.

```sh
python3 -B tools/benchmark_ichnora.py /path/to/ichnora --check-ccache
```

The benchmark copies sources from the local commit into a temporary project,
vendors offline, builds `./cmd/ichnora` and runs the real `internal/store`
tests with temporary databases. It leaves the checkout and live service
alone. Each timed JSON record covers one `verify` request, including tests
and output publication. Setup and the independent digest check run outside
the timer. The benchmark checks a cold build, a warm hit, a test-only edit,
an embedded SQL edit and a rebuild after removing the temporary cached
executable. Every run checks the executable digest, invalidated action IDs and fresh
test counts. The JSON lines also carry the planning and execution statistics.

The optional `--check-ccache` repeats the rebuild with an empty Go cache.
It requires the same executable bytes and reports how many C objects
`ccache` served during this last request.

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

### Concurrent requests

Use the same private `SANGULUM_BUILD_HOME` on a local filesystem for all
requests that should share work. Live requests also share the slots for build
and test commands. There is one slot for every two CPUs, from 1 to 8, and each
command can use as many threads, but at least 2. Together they can have more
threads than there are CPUs, because a compiler is busy on all of them only for
a part of its time.

Set `SANGULUM_BUILD_CPUS` to leave room for other programs, to save memory or if
a container limits the CPU time by a quota, which Build does not see. Eight
Blood compilers can need 3 GiB and more. Requests with different settings can
work side by side: one with fewer slots waits for the first of them only. The
setting changes neither a plan nor a fingerprint nor the bytes of an artifact.

Independent actions of one request can use all slots. When a slot becomes free
the scheduler can start another ready action. Every action waits for all its
prerequisites to succeed. A failed action skips only its dependents. Commands
can finish in any order. The report and action diagnostics follow plan order and
artifacts remain sorted by path. A child process may briefly outlive a killed
request.

Waiting for an eligible build leaves the command slots available to other ready
actions. Each request runs its own tests, even when all builds are shared.

On a miss, one request reserves the build and checks the index again.
If another request supplied a matching result in the meantime, the waiting
request verifies the bytes and reports `joined`. An immediate hit is
`reused`. A miss after waiting still requires a build. This can happen if
the producer stopped, storage failed, the object was evicted or a different
edit replaced the latest record for the same build ID.

The private `jobs/` directory holds up to 8 command locks and 256 build
locks. A fingerprint prefix selects the lock. Unrelated builds can briefly
queue behind each other, but sharing requires a full fingerprint match.
The operating system releases locks on process exit. Leave the directories
in place while any request is running.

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
