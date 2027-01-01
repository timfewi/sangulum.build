#!/usr/bin/env bash
# Runs every check that works without the Engine, as `just check` and CI do. Blood builds the programs
# for it, so it also works while Sangulum Build cannot build itself.
set -euo pipefail

unset CDPATH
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
biome format biome.json examples

echo "== manifests"
tools/lists.sh > "$programs/lists"
mapfile -d '' -t files < "$programs/lists"
for file in BUILD.sangulum examples/flake/BUILD.sangulum examples/hello-{blood,c,cpp,go,rust,sqlite}/BUILD.sangulum fixtures/{crates,diamond,libraries,workspace}/BUILD.sangulum "${files[@]}"; do
    "$language" fmt < "$file" | cmp - "$file"
done

echo "== tests"
plan=$("$planner" plan sangulum-lang --json)
files=$(python3 -B tools/check_report.py plan sangulum sangulum-lang <<< "$plan")
mapfile -t tests <<< "$files"
(umask 077 && BLOOD_NO_VERDICT_CACHE=1 blood --frozen test "${tests[@]}")
python3 -B tools/test_check_report.py
python3 -B tools/test_lists.py
SANGULUM_PROGRAMS=$programs python3 -B tools/test_evidence.py Plans

echo "== command line"
version=$("$planner" --version)
version=${version#sangulum }
expect "version of sangulum-lang" "$("$language" --version)" "sangulum-lang $version"
expect "version in README.md" "$(grep -o '[0-9.]* is still in development' README.md)" "$version is still in development"
expect "latest version in CHANGELOG.md" "$(grep -m1 -o '^## \[[0-9.]*\]' CHANGELOG.md)" "## [$version]"
help=$("$planner" --help)
expect "help in docs/cli.md" "$(sed -n '/^```text$/,/^```$/p' docs/cli.md | sed '1d;/^```$/Q')" "$help"
SANGULUM_PROGRAMS=$programs python3 -B tools/test_docs.py
formatted=$("$planner" lang fmt < BUILD.sangulum)
expect "sangulum lang" "$formatted" "$(< BUILD.sangulum)"
# Stands in for the Engine and tells how it was called.
printf '#!/bin/sh\nprintf "%%s:" "$SANGULUM_HOME" "$@"\nexit 7\n' > "$programs/sangulum-engine"
chmod +x "$programs/sangulum-engine"
code=0
passed=$(SANGULUM_HOME=/state "$planner" engine exec 'a b' -- true --json) || code=$?
expect "sangulum engine" "$code $passed" "7 /state:exec:a b:--:true:--json:"
plan=$("$planner" plan compiler --project fixtures/diamond)
expect "plan" "$plan" "$(printf '%s\n' compiler:test core:build core:test parser:build parser:test compiler:build)"
affected=$("$planner" affected --project fixtures/diamond --changed src/parser.blood)
expect "affected" "$affected" "$(printf '%s\n' compiler parser)"
why=$("$planner" explain compiler --project fixtures/diamond --changed src/parser.blood)
expect "explain" "$why" "$(printf '%s\n' 'compiler is affected by changes to inputs of parser: src/parser.blood' 'path from the edit: parser, compiler')"
echo "== agent contract"
manifest=fixtures/diamond/BUILD.sangulum
base=$("$language" id "$manifest")
"$language" impact "$manifest" < examples/policy.json > "$programs/impact.json"
"$language" certificate > "$programs/certificate.json"
"$planner" agent plan --project fixtures/diamond --json < examples/agent-request.json > "$programs/plan.json"
check-jsonschema --schemafile docs/agent-v1.schema.json examples/agent-request.json "$programs/"{impact,certificate,plan}.json
grep -Fq "\"manifest_id\":\"$base\"" "$programs/plan.json"
"$language" merge "$manifest" "$manifest" "$manifest" "$manifest" < examples/obligations.json > /dev/null
right="$programs/BUILD.sangulum"
"$language" add_dependency "$manifest" "$base" parser formatter examples/grant.json > "$right"
code=0
merged=$("$language" merge "$manifest" "$manifest" "$right" "$right" < examples/obligations.json) || code=$?
expect "incompatible edits" "$code" 1
grep -Fq '"merged":{"verdict":"refuted","affected":["compiler","formatter","parser"]' <<< "$merged"
echo "ok"
