# Describe a project

## Start with one target

Identify the entry point, files read by the compiler and test runner, real
tests, and the output to keep. Choose the [language rule](rules.md). For
a Blood package with the files in [hello-blood](../../../../examples/hello-blood),
this is a complete `BUILD.sangulum` next to `package.blood`.

```sangulum
target hello {
    rule "blood-program"
    entry "hello.main"
    inputs ["package.blood", "package.lock", "src/main.blood", test "src/main_tests.blood"]
    outputs ["build/hello"]
    needs []
}
```

- **`rule`** selects fixed commands. A `-program` builds one executable and
  runs its tests. A `-library` checks or packages shared sources and can
  have tests. A standalone `-test` runs tests with no build output.
- **`entry`** identifies the program's starting point. Here `hello.main`
  names a Blood function. For a Go program in the project root use `"."`.
  For a C program use the path to the source with `main`.
- **`inputs`** lists files the target owns. Include package metadata, locks,
  headers, resources, fixtures and vendored files the commands read.
  `test` marks a file whose tests must run. A program or standalone test
  needs at least one such file. A test-looking name alone can leave a
  Blood test unselected.
- **`needs`** lists direct target names without quotes. Use `needs [core]`
  when the target depends on `core`. Rules select files from dependencies.
  A consumer compiles the necessary sources itself. A standalone test in
  `needs` contributes its verdict and keeps its private inputs separate.
- **`outputs`** declares what to publish. An output cannot be equal to,
  contain or sit below another output, an input, a manifest or a file list.
  Siblings such as `build/hello` and `build/worker` can share a directory.

Use literal project-relative paths with `/`. Each input must be a readable
regular file. Avoid links, globs, absolute paths and `..`. Put `//` comments
on their own lines above the item they explain.

## Move a growing directory into a file list

Replace the example's `inputs` field with
`inputs ["package.blood", "package.lock", list "src/hello.files"]`.
Put the following in `src/hello.files`.

```sangulum
source "main.blood"
test "main_tests.blood"
```

Read each path from the directory of the list. Writing `src/main.blood`
here would look for `src/src/main.blood`. Use one `source` or `test` per line,
without commas, nested lists or duplicate declarations. The list itself
is part of the manifest. Editing a shared list affects all its users.

## Check the result

Run in the project containing the example. The second command applies
only after introducing the list.

```sh
sangulum lang fmt < BUILD.sangulum
sangulum lang fmt < src/hello.files
sangulum lang owners BUILD.sangulum src/main_tests.blood --json
sangulum plan hello --json
```

`fmt` prints the formatted text. Preserve comments and review changes
before applying them. Never redirect onto the input file. Confirm that
`owners` reports the role `test` and that the test command in `actions`
selects the intended file. Use [verify](verify.md) for execution evidence.

## Fix a refused plan

| Code | Correction |
| --- | --- |
| `invalid_manifest` | Read the file, line, column and field. Check commas, path bases, missing inputs and links. |
| `undeclared_source` | Inspect the suggested owner. Add a source or select its tests in the nearest appropriate list. Use one top-level `excluded` list only for files deliberately outside every target. |
| `missing_dependency` or `unknown_target` | Compare the name with the actual `target` declarations. |
| `cycle` | Follow the printed chain of dependencies. Move common inputs into a lower-level library if both sides need them. |
| `output_collision` | Give each output its own path. One output cannot contain another. |

For example, if you add `src/extra_tests.blood` and the plan reports
`undeclared_source`, put `test "extra_tests.blood"` in `src/hello.files`.
Repeat the plan and inspect the test command. If a separate manual test
must stay outside *all* targets, an explicit declaration such as
`excluded ["manual/smoke.blood"]` belongs outside the target blocks.
Excluding a directory also excludes future files below it.

The source scan is language-specific and can miss data files. Check
`actions[].inputs` even after a successful plan. See [the full manifest rules](../../../../docs/manifest.md).
