#!/usr/bin/env bash
# Runs every check that works without the Engine, as `just check` and CI do. Blood builds the programs
# for it, so it also works while Sangulum Build cannot build itself.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
unset SANGULUM_ENGINE

programs=$(mktemp -d "${TMPDIR:-/tmp}/sangulum-check.XXXXXXXX")
trap 'rm -rf -- "$programs"' EXIT
planner=$programs/sangulum
language=$programs/sangulum-lang

# Compares $2 with $3. Assign a result before the call, so that `set -e` sees the status of its command.
expect() {
    if [[ $2 != "$3" ]]; then
        printf 'error: %s\nexpected:\n%s\nfound:\n%s\n' "$1" "$3" "$2" >&2
        exit 1
    fi
}

echo "== sources"
blood --frozen check
blood --frozen lint
blood --frozen build sangulum_build.main -o "$planner"
blood --frozen build sangulum_build.lang.main -o "$language"
biome format biome.json examples benchmarks/diamond.json

echo "== manifests"
for manifest in BUILD.sangulum examples/hello-{go,cgo}/BUILD.sangulum fixtures/diamond/BUILD.sangulum; do
    "$language" fmt < "$manifest" | cmp - "$manifest"
done
sources=$(find src -name '*.blood' | LC_ALL=C sort)
changed=()
while IFS= read -r file; do changed+=(--changed "$file"); done <<< "$sources"
affected=$("$planner" affected "${changed[@]}")
undeclared=$(sed -n 's/^undeclared: //p' <<< "$affected")
engine_tests=$(grep '_engine_tests\.blood$' <<< "$sources")
expect "sources that no target lists" "$undeclared" "$engine_tests"

echo "== tests"
plan=$("$planner" plan sangulum-lang --json)
files=$(python3 -B tools/check_report.py plan sangulum sangulum-lang <<< "$plan")
mapfile -t tests <<< "$files"
(umask 077 && BLOOD_NO_VERDICT_CACHE=1 blood --frozen test "${tests[@]}")
python3 -B tools/test_benchmark.py
python3 -B tools/test_check_report.py
SANGULUM_PROGRAMS=$programs python3 -B tools/test_evidence.py Plans
python3 -B tools/benchmark.py summary > /dev/null

echo "== command line"
plan=$("$planner" plan compiler --project fixtures/diamond)
expect "plan" "$plan" "$(printf '%s\n' compiler:test core:build core:test parser:build parser:test compiler:build)"
affected=$("$planner" affected --project fixtures/diamond --changed src/parser.blood)
expect "affected" "$affected" "$(printf '%s\n' compiler parser)"
why=$("$planner" explain compiler --project fixtures/diamond --changed src/parser.blood)
expect "explain" "$why" "$(printf '%s\n' 'compiler is affected by changes to inputs of parser: src/parser.blood' 'path from the edit: parser, compiler')"
"$language" impact fixtures/diamond/BUILD.sangulum < examples/policy.json > /dev/null
echo "ok"
