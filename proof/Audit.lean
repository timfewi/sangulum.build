import Check
import Lean.Elab.Command
import Lean.Util.CollectAxioms

open Lean Elab Command

namespace Audit

def inspectDeclaration (name : Name) : CommandElabM (Array Name) := do
  let deps ← collectAxioms name
  for dep in deps do
    unless [``propext, ``Classical.choice, ``Quot.sound].contains dep do
      throwError "prohibited dependency {dep} in {name}"
  return deps

run_cmd do
  let env ← getEnv
  let mut seen := #[]
  let mut used := #[]
  for (mod, i) in env.header.moduleNames.zipIdx do
    if mod.getRoot == `Sangulum || mod == `Check then
      for name in env.header.moduleData[i]!.constNames do
        seen := seen.push name
        for dep in ← inspectDeclaration name do
          unless used.contains dep do used := used.push dep
  for required in [``Sangulum.impact_exact, ``Sangulum.canonical, ``Sangulum.check_proved,
      ``Sangulum.certificate_sound, ``Sangulum.Example.counterexample, ``main] do
    unless seen.contains required do throwError "missing declaration {required}"
  logInfo m!"Audited {seen.size} declarations. Axioms used {used}"

end Audit
