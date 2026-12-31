#!/usr/bin/env bash
# Builds the package of flake.nix and lets it verify every example twice, as CI does. The programs get no variable but
# HOME and a PATH whose tools fail, so the package has to bring all of them. The second run must reuse what the first
# one built.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
package=$(nix build --no-link --print-out-paths --no-update-lock-file .#default)
work=$(realpath -- "$(mktemp -d "${TMPDIR:-/tmp}/sangulum-package.XXXXXXXX")")
trap 'chmod -R u+w "$work" && rm -rf -- "$work"' EXIT

mkdir "$work/home" "$work/examples" "$work/unusable"
# BusyBox has these names too, but without the options that the Engine needs.
for tool in chmod cp find tar; do
    printf '#!/bin/sh\necho "error: the package started %s of the caller" >&2\nexit 1\n' "$tool" > "$work/unusable/$tool"
    chmod +x "$work/unusable/$tool"
done
cp -R examples/hello-* "$work/examples"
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
# Prints a value of the JSON object on stdin, found by the Python expression $1.
pick() { python3 -I -c "import json, sys; answer = json.load(sys.stdin); print($1)"; }

# The Engine on its own builds a Blood package, which must name its entry for that. It shares a build only if it finds
# all tools of the package in the Nix store.
for expected in built hit; do
    base=$(isolated SANGULUM_HOME="$work/engine" "$package/bin/sangulum-engine" prepare --source ../recipe --rev HEAD \
        --name "$expected" --recipe blood-v1 --reuse artifact --json) || { printf '%s\n' "$base" >&2; exit 1; }
    found=$(pick 'answer["work"]["status"]' <<< "$base")
    [[ $found == "$expected" ]] || {
        printf 'error: the recipe of the Engine was %s, not %s: %s\n' "$found" "$expected" "$(pick 'answer["work"]["reason"]' <<< "$base")" >&2
        exit 1
    }
    greeting=$("$(pick 'answer["env"]["SANGULUM_OUTPUT_DIR"]' <<< "$base")/program")
    [[ $greeting == "Hello, Sangulum!" ]] || { printf 'error: the program of the Engine printed %s\n' "$greeting" >&2; exit 1; }
    printf 'recipe: %s\n' "$expected"
done

for project in hello-*; do
    for expected in executed reused; do
        report=$(sangulum verify hello --project "$project" --json)
        found=$(pick '[action["decision"] for action in answer["actions"] if action["id"] == "hello:build"][0]' <<< "$report")
        [[ $found == "$expected" ]] || { printf 'error: %s was %s, not %s\n' "$project" "$found" "$expected" >&2; exit 1; }
        printf '%s\n' "$project: $expected"
    done
done
