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
