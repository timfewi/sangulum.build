# Diamond fixture

A tiny arithmetic language in four Blood programs. `parser` and `formatter`
depend on `core`, `compiler` depends on `parser`:

```text
core <- parser <- compiler
core <- formatter
```

| Target | Input | Output for `2*(3+4)` |
| --- | --- | --- |
| `core` | `src/core.blood` | One token per line |
| `parser` | `src/parser.blood` | `(* 2 (+ 3 4))` |
| `formatter` | `src/formatter.blood` | `2 * (3 + 4)` |
| `compiler` | `src/compiler.blood` | Instructions for a stack machine, such as `push 2` |

Every program takes the expression as its first argument and uses `2 * (3 + 4)`
without one. `parser` and `compiler` exit with 1 if the text is no expression.
`core` and `formatter` only look at the tokens and accept `1 +` too. All four exit
with 1 at a character that belongs to no token.

[`sangulum-build.json`](sangulum-build.json) declares the targets. The
[CLI reference](../../docs/cli.md#manifest) explains the format. These are the
commands of its rule for `compiler`, run in this directory:

```sh
blood --frozen build diamond.compiler.main --dev -o build/compiler
blood --frozen test src/compiler.blood
build/compiler '2*(3+4)'
```

This file belongs to no target, so an edit of it affects none.
