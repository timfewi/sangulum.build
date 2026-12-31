#!/usr/bin/env bash
# Prints the path of every tracked file list, each with a zero byte after it. The name `*.files` is reserved for
# them. Refuses a name that a tool could take for something else, and a path with a link in any of its parts.
set -euo pipefail
export LC_ALL=C

unset CDPATH
cd -P "$(dirname "${BASH_SOURCE[0]}")/.."
git ls-files -z | while IFS= read -r -d '' file; do
    [[ $file == *.files ]] || continue
    if [[ ! $file =~ ^[A-Za-z0-9_][A-Za-z0-9_./-]*$ ]]; then
        printf 'error: rename the list %q, only letters, digits and _ . / - are allowed\n' "$file" >&2
        exit 1
    fi
    part=$file
    while [[ ! -L $part && $part == */* ]]; do part=${part%/*}; done
    if [[ -L $part || ! -f $file ]]; then
        printf 'error: %s must be a regular file without a link in its path\n' "$file" >&2
        exit 1
    fi
    # The formatter takes a file for a list or a manifest by its first word.
    first=$(grep -Evm1 '^[[:space:]]*(//|$)' -- "$file" || true)
    if [[ ! $first =~ ^[[:space:]]*(source|test)([[:space:]\"]|$) ]]; then
        printf 'error: %s is no list, it must start with `source` or `test`\n' "$file" >&2
        exit 1
    fi
    printf '%s\0' "$file"
done
