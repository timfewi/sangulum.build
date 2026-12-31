#!/usr/bin/env bash
# Writes BUILD.sangulum and the lists of this repository in the standard layout. A refused file stays as it is.
set -euo pipefail

unset CDPATH
cd -P "$(dirname "${BASH_SOURCE[0]}")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/sangulum-format.XXXXXXXX")
new=
trap 'rm -rf -- "$work" ${new:+"$new"}' EXIT

blood --frozen build sangulum_build.lang.main -o "$work/sangulum-lang"
tools/lists.sh > "$work/lists"
mapfile -d '' -t files < "$work/lists"
if [[ -L BUILD.sangulum || ! -f BUILD.sangulum ]]; then
    echo "error: BUILD.sangulum must be a regular file" >&2
    exit 1
fi
for file in BUILD.sangulum "${files[@]}"; do
    new=$(mktemp "$(dirname "$file")/.format.XXXXXXXX")
    "$work/sangulum-lang" fmt < "$file" > "$new"
    chmod --reference="$file" -- "$new"
    mv -f -- "$new" "$file"
    new=
done
