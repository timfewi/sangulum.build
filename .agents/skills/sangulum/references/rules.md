# Choose the right rule

For [Nix flakes](#locked-nix-flakes), choose a flake attribute. For a
compiler, combine a language prefix with `-program`, `-library` or `-test`. The table
links to complete manifests in Sangulum Build. Each program is named
`hello`, so `sangulum plan hello --project examples/hello-go --json` works
with the directory of any row.

| Language and prefix | Program entry | What to mark as `test` |
| --- | --- | --- |
| [Blood](../../../../examples/hello-blood/BUILD.sangulum) `blood` | `"hello.main"` | Each file containing selected `test` blocks |
| [C](../../../../examples/hello-c/BUILD.sangulum) `c` | `"src/main.c"` | Each test source with its own `main` |
| [C++](../../../../examples/hello-cpp/BUILD.sangulum) `cpp` | `"src/main.cpp"` | Each test source with its own `main` |
| [Go](../../../../examples/hello-go/BUILD.sangulum) `go` | `"."` or `"./cmd/app"` | Each owned `*_test.go` file |
| [Java](../../../../examples/hello-java/BUILD.sangulum) `java` | `"src/app/Main.java"` | Each test class source with a runnable `main` |
| [Rust](../../../../examples/hello-rust/BUILD.sangulum) `rust` | `"src/main.rs"` | Crate roots for unit tests and files such as `tests/output.rs` for integration tests |

## Files that are easy to miss

- **Blood** — Each single-package target needs `package.blood` and
  `package.lock`. For a [workspace](../../../../fixtures/workspace/BUILD.sangulum),
  declare `workspace.blood` on all Blood targets, the root lock if present,
  and package files and sources for every member. Blood loads all members,
  including ones the requested function never calls.
- **C and C++** — Declare every included header. A library can compile
  without an output or produce an archive. Tests omit the program's entry
  source. Put functions shared with tests in a separate source file.
  A C++ target can use a C library. A C target cannot link a C++ library.
- **Go** — Include root `go.mod` in each target and a non-test source in
  the entry package for builds. Declare embedded data, local packages and
  any required `go.sum`, `vendor/modules.txt` and vendored files. The rule
  disables module downloads. Each selected package needs a runnable test.
- **Java** — Use a `.jar` output for a program. List dependency archives and
  files under `resources/`. The resource name starts after `resources/`.
  Put test-only resources under `test/` or `tests/`. A test can start a
  framework, but it must propagate failures through its own exit status.
- **Rust** — Include `Cargo.lock`, the root and member `Cargo.toml` files,
  build scripts, required modules and vendored dependencies with their
  Cargo configuration. Cargo runs frozen. Mark the root of a unit test
  crate even when its tests live in a submodule. Ignored tests and empty
  test crates cannot prove a fresh run. See the [workspace](../../../../fixtures/crates/BUILD.sangulum).

## Locked Nix flakes

Use `nix-build` for `packages.SYSTEM.NAME` or `nix-check` for
`checks.SYSTEM.NAME`. Share the root `flake.nix` and `flake.lock` with
`list "flake.files"`, as in the [flake example](../../../../examples/flake).
Declare the remaining sources and leave out `outputs`, `native` and `profile`.
Populate the Nix store first. The commands run offline.

Checks always rebuild. To verify a package too, mark `test "flake.nix"`
in its inputs. One matching rebuild counts as one test. Inspect
`actions[].nix` for the derivation and store outputs. See the
[flake rules](../../../../docs/manifest.md#nix-flakes) for details.

## Share a library or separate a test

The [mixed example](../../../../fixtures/libraries/BUILD.sangulum) contains
a library `calc` and a standalone `calc-tests`. The library declares
`entry "./calc"` and produces `build/calc.a`. The test declares `go.mod`,
the test files and `needs [calc]`. It needs neither an entry nor an output.

```sh
sangulum plan calc-tests --project fixtures/libraries --json
sangulum plan suite --project fixtures/libraries
```

A Go library requires an archive. Other languages can check a library
without producing a file. Only Go and Rust libraries take an `entry`.
For a standalone test, omit `entry` and `outputs`.

## Select native support and build profile

| Need | Declaration |
| --- | --- |
| Blood FFI or Go with C | `native ["c"]`, plus the native inputs. Blood also needs its FFI declarations. |
| [Go with SQLite](../../../../examples/hello-sqlite/BUILD.sangulum) | `native ["c", "sqlite3"]` |
| C, C++ or Rust with SQLite | `native ["sqlite3"]`. C support is implicit. |
| Optimized executable or archive in Blood, C, C++ or Rust | `profile "release"` changes the build. The test command stays the same. |

Java has no `native` field. Blood cannot select SQLite. Go and Java have no
`profile`. For other constraints see [the language reference](../../../../docs/manifest.md#languages).
