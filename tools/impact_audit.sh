#!/usr/bin/env bash
# Feed deliberately unsound modules to the same guard, without saving any oleans.
set -euo pipefail
cd "$(dirname "$0")/../proof"
lake build Audit
lake env leanchecker -v Sangulum Check
reject() {
    local expected=$1 source=$2 out
    if out=$(lake env lean --stdin 2>&1 <<LEAN
import Audit
$source
run_cmd do
  let _ ← Audit.inspectDeclaration (Lean.Name.mkSimple "contaminated")
LEAN
    ); then
        echo "audit accepted $expected" >&2
        exit 1
    fi
    if ! grep -Fq "prohibited dependency $expected in contaminated" <<< "$out"; then
        echo "$out" >&2
        exit 1
    fi
    echo "audit rejected $expected"
}
reject unsound $'axiom unsound : False\ntheorem contaminated : True := False.elim unsound'
reject sorryAx 'theorem contaminated : True := by sorry'
