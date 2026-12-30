set shell := ["bash", "-euo", "pipefail", "-c"]
set positional-arguments

import? '.githooks/local.just'

[private]
default:
    @printf '%s  ·  just <recipe>\n' "${PWD##*/}"
    @just --list --unsorted --list-heading ''

# ── Development ───────────────────────────────────────────────────────────────

# Let Sangulum Build build and test itself; both programs end up in build/.
[group('Development')]
build:
    @tools/self_build.sh

# Run Blood tests; accepts files and filters such as -k TEXT.
[group('Development')]
test *args:
    @umask 077 && BLOOD_JOBS="${BLOOD_JOBS:-2}" blood --frozen test "$@"

# Write BUILD.sangulum in the standard layout; a refused manifest stays as it is.
[group('Development')]
format:
    @test -f BUILD.sangulum -a ! -L BUILD.sangulum || { echo "error: BUILD.sangulum must be a regular file" >&2; exit 1; }
    @new=$(mktemp ./.BUILD.sangulum.XXXXXXXX); trap 'rm -f -- "$new"' EXIT; \
        blood --frozen run sangulum_build.lang.main -- fmt < BUILD.sangulum > "$new"; \
        chmod --reference=BUILD.sangulum -- "$new"; mv -f -- "$new" BUILD.sangulum

# ── Checks ────────────────────────────────────────────────────────────────────

# Check, lint and test everything that needs no Engine, as CI does.
[group('Checks')]
check:
    @tools/check.sh

# ── Optional Lean verification (nix develop .#proof) ────────────────────────────

# Build the proof, axiom audit and independent JSON checker.
[group('Proof')]
prove:
    @test "leanprover/lean4:v$(lean --short-version)" = "$(cat proof/lean-toolchain)" || { echo "Use nix develop .#proof for the pinned Lean version" >&2; exit 1; }
    @cd proof && lake build

# Replay declarations in the kernel and check that forbidden dependencies fail.
[group('Proof')]
proof-audit: prove
    @bash tools/impact_audit.sh

# Exercise record verification and the compiled JSON protocol.
[group('Proof')]
proof-test: proof-audit
    @cd proof && lake env lean Tests.lean
    @python3 -B tools/test_impact.py

[private]
impact-batch:
    @mkdir -p build
    @blood --frozen build sangulum_build.impact_batch.main -o build/impact-batch

# Compare the verified reference with Blood on the complete case matrix.
[group('Proof')]
differential: prove impact-batch
    @python3 -B tools/impact_compare.py

# Measure standalone Lean and Blood requests, including JSON and startup.
[group('Proof')]
proof-benchmark: prove impact-batch
    @python3 -B tools/impact_compare.py --benchmark

# Run all local verification gates, including the Engine suite.
[group('Proof')]
verify: check build proof-test differential
    @umask 077 && BLOOD_JOBS=2 BLOOD_NO_VERDICT_CACHE=1 blood --frozen test
    @python3 -B tools/test_evidence.py
