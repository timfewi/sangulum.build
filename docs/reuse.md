# Reuse and incremental builds

`verify` keeps what it learned in the private state directory, `SANGULUM_BUILD_HOME` or its
[default](cli.md#verify). The next request takes over each build for which it finds a matching record and an intact
artifact, see [build reuse](#build-reuse), and runs all others whose prerequisites succeed. It never
takes over the result of a test, so each of them runs again under the same condition. `plan`, `affected` and `explain` neither read nor write
this directory.

| Directory | Contents |
| --- | --- |
| `incremental/` | The last successful [computation](#incremental-planning) of each project and target |
| `index/`, `objects/` | The records and bytes of [finished builds](#build-reuse) |
| `blood-cache/`, `ccache/`, `cgo-cache/`, `go-cache/` | Caches that the [compilers](#build-reuse) manage themselves |
| `jobs/` | Locks for [concurrent requests](#concurrent-requests) |
| `outputs/` | Copies that [`--keep-outputs`](cli.md#keeping-executables) made for you |

## Incremental planning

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

## Build reuse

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
cache. So does a target with [`native`](manifest.md#native-code), because the compiler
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

For Go with [`native`](manifest.md#native-code), the executable key covers every staged path and byte,
the compiler and Go toolchain, the build tag and the exact compile and link
settings. With `sqlite3` it also covers the resolved header and shared library
in the immutable Nix store. Go's own cache lives in the private `cgo-cache/` directory, separate
from `go-cache/` and the object budget. An input digest in `CGO_CFLAGS` and in
the `-asmflags` of `GOFLAGS` also invalidates native compilation and Go assembly when a header
outside a package or a linked archive changes. The standard library stays cached.

A Rust target is eligible if the shell, `env`, Cargo, `rustc`, the C compiler, the Unix tools of its script and SQLite
lie in the immutable Nix store. Its key covers every staged path and byte, all these tools and the exact
command. An edit of an integration test with the word `test` leaves the program as it is, one of a unit test does
not. If a file called `build.rs` has a string that starts with an absolute path or has one behind `=`, the target is
always built again, because the script could ask for a file of the host. As in C, this search for the usual spellings
helps but is no guarantee, and it leaves out macros and build scripts with another name. Build keeps no compiled
crates across requests yet.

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
before any command of a target with `native` or in C, C++ or Rust runs. The compiler and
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

## Concurrent requests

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

## Measuring incremental work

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

## Local Ichnora benchmark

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
