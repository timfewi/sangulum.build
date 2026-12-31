#!/usr/bin/env bash
# Lets Sangulum Build build itself, as `just build` and CI do. Blood builds stage 1, stage 1 builds stage 2
# and stage 2 builds stage 3. Stages 2 and 3 start without a cache and must run every Blood test that needs
# no Engine. They must be the same bytes. Only then are the programs of stage 3 copied to build/.
#
# Needs the environment of `verify`, see docs/cli.md.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
: "${SANGULUM_ENGINE:?must be the absolute path of the Engine executable}"

work=$(mktemp -d "${TMPDIR:-/tmp}/sangulum-self-build.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT

programs=(sangulum sangulum-lang)

# Builds and tests every program with the Build executable $1 for the stage $2.
build_stage() {
    local report
    printf '%s\n' "$2: build and test with $1"
    report=$(SANGULUM_BUILD_HOME=$work/$2 "$1" verify sangulum-lang --keep-outputs programs --json)
    python3 -B tools/check_report.py verify "${programs[@]}" <<< "$report"
}

printf '%s\n' "stage1: build with blood"
blood --frozen build sangulum_build.main -o "$work/stage1"
build_stage "$work/stage1" stage2
stage2=$work/stage2/outputs/programs/build
build_stage "$stage2/sangulum" stage3
stage3=$work/stage3/outputs/programs/build

for program in "${programs[@]}"; do
    cmp "$stage2/$program" "$stage3/$program"
    sha256sum "$stage3/$program" | sed "s| .*|  $program|"
done
printf '%s\n' "stage2 and stage3 are identical, and both ran every listed test"
"$stage3/sangulum" engine --version

mkdir -p build
for program in "${programs[@]}"; do install -T -m 755 "$stage3/$program" "build/$program"; done
