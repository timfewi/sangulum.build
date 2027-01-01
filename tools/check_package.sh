#!/usr/bin/env bash
# Builds the package of flake.nix and lets it verify every example twice, as CI does. The programs get no variable but
# HOME and a PATH whose tools fail, so the package has to bring all of them. The second run must reuse compiler
# outputs. Nix compares fresh rebuilds with the store.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
schema=$PWD/docs/agent-v1.schema.json
package=$(nix build --no-link --print-out-paths --no-update-lock-file .#default)
work=$(realpath -- "$(mktemp -d "${TMPDIR:-/tmp}/sangulum-package.XXXXXXXX")")
trap 'chmod -R u+w "$work" && rm -rf -- "$work"' EXIT

mkdir "$work/home" "$work/examples" "$work/unusable"
# BusyBox has these names too, but without the options that the Engine needs.
for tool in chmod cp find tar; do
    printf '#!/bin/sh\necho "error: the package started %s of the caller" >&2\nexit 1\n' "$tool" > "$work/unusable/$tool"
    chmod +x "$work/unusable/$tool"
done
cp -R examples/hello-* examples/flake "$work/examples"
cp -R examples/hello-blood "$work/recipe"
sed -i 's/^    src: .*/&\n    entry: "hello.main"/' "$work/recipe/package.blood"
cd "$work/examples"
isolated() { env -i HOME="$work/home" PATH="$work/unusable" "$@"; }
sangulum() { isolated "$package/bin/sangulum" "$@"; }

git=$(command -v git)
for project in "$work/examples" "$work/recipe"; do
    isolated "$git" -C "$project" init --quiet
    isolated "$git" -C "$project" add --all
    isolated "$git" -C "$project" -c user.name=check -c user.email=check@localhost commit --quiet --message check
done

sangulum --version
sangulum engine
sangulum engine --version
sangulum lang --version

# The Engine on its own builds a Blood package, which must name its entry for that. It shares a build only if it finds
# all tools of the package in the Nix store.
for expected in built hit; do
    base=$(isolated SANGULUM_HOME="$work/engine" "$package/bin/sangulum-engine" prepare --source ../recipe --rev HEAD \
        --name "$expected" --recipe blood-v1 --reuse artifact --json) || { printf '%s\n' "$base" >&2; exit 1; }
    found=$(jq -er '.work.status' <<< "$base")
    [[ $found == "$expected" ]] || {
        printf 'error: the recipe of the Engine was %s, not %s: %s\n' "$found" "$expected" "$(jq -r '.work.reason' <<< "$base")" >&2
        exit 1
    }
    greeting=$("$(jq -er '.env.SANGULUM_OUTPUT_DIR' <<< "$base")/program")
    [[ $greeting == "Hello, Sangulum!" ]] || { printf 'error: the program of the Engine printed %s\n' "$greeting" >&2; exit 1; }
    printf 'recipe: %s\n' "$expected"
done

for project in hello-*; do
    for expected in executed reused; do
        report=$(sangulum verify hello --project "$project" --json) || { printf '%s\n' "$report" >&2; exit 1; }
        jq -e --arg expected "$expected" '
            .schema_version == 1 and .operation == "verify" and .ok and
            [.actions[] | select(.id == "hello:build").decision] == [$expected] and
            (.artifacts | length > 0) and
            ([.actions[] | select(.kind == "test")] | length > 0 and
             all(.decision == "executed" and .tests.executed > 0 and .tests.passed == .tests.executed
                 and .tests.failed == 0 and .tests.cached == 0))
        ' <<< "$report" || { printf 'error: %s %s\n%s\n' "$project" "$expected" "$report" >&2; exit 1; }
        hashes=$(jq -c '.artifacts' <<< "$report")
        if [[ $expected == executed ]]; then cold=$hashes; fi
        [[ $cold == "$hashes" ]] || { echo "error: $project artifacts changed" >&2; exit 1; }
        printf '%s\n' "$project: $expected"
    done
done

echo "== Nix store"
report=$(sangulum verify greeting --project flake --json) || { printf '%s\n' "$report" >&2; exit 1; }
jq -e '.ok and .artifacts == [] and [.actions[].reason] == ["nix_store", "nix_store", "tests_always_run"]
    and .actions[1].nix == .actions[2].nix and .actions[2].tests.passed == 1' <<< "$report"
request='{"schema_version":1,"changed":["flake.files"]}'
code=0
missing=$(sangulum agent plan --json --project flake <<< "$request") || code=$?
[[ $code == 1 ]]
jq -e '.error.code == "missing_coverage" and .missing_tests == ["message"]' <<< "$missing"
sed -i 's/^source "flake.nix"$/test "flake.nix"/' flake/flake.files
sangulum agent verify --json --project flake <<< "$request" > "$work/flake.json"
check-jsonschema --schemafile "$schema" "$work/flake.json"
jq -e '.ok and .tests == ["message:test", "greeting:test"] and .missing_tests == []
    and all(.actions[]; .decision == "executed" and .nix.outputs.out != null)
    and all(.actions[] | select(.kind == "test"); .tests.executed == 1 and .tests.passed == 1)' "$work/flake.json"
isolated "$git" restore -- flake/flake.files

echo "== CLI v1"
for command in affected "explain hello" plan; do
    read -ra args <<< "$command"
    sangulum "${args[@]}" --project hello-c --changed src/main.c --json |
        jq -e --arg op "${args[0]}" '.schema_version == 1 and .operation == $op and .ok'
done
order='["greeting:build","hello:build","hello:test"]'
sangulum plan --project hello-c --changed src/main.c --json | jq -e --argjson ids "$order" '[.actions[].id] == $ids'
code=0
failure=$(sangulum plan absent --project hello-c --json) || code=$?
[[ $code == 1 ]]
jq -e '.ok == false and .error.code == "unknown_target"' <<< "$failure"
code=0
failure=$(sangulum explain hello --project hello-c --json) || code=$?
[[ $code == 2 ]]
jq -e '.ok == false and .error.code == "usage"' <<< "$failure"
sangulum engine --json | jq -e '.schema_version == 1 and .operation == "engine" and .ok and .engine.available'
sangulum agent verify --json --project hello-c <<< '{"schema_version":1,"changed":["src/main.c"]}' > "$work/response.json"
check-jsonschema --schemafile "$schema" "$work/response.json"
jq -e --argjson ids "$order" '.ok and .mode == "verify" and [.actions[].id] == $ids' "$work/response.json"
status=$(isolated "$git" status --porcelain --untracked-files=all)
[[ -z $status ]] || { echo "error: verification changed the examples" >&2; exit 1; }
