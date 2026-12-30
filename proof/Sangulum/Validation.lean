import Sangulum.Verdict

/-! Executable boundary checks. Correctness of validation is tested separately. -/
namespace Sangulum
open Std

def goodName (s : String) : Bool :=
  s.utf8ByteSize ≤ 64 && (s.toList.head?.any Char.isAlphanum) &&
    s.toList.all (fun c => c.isAlphanum || c == '.' || c == '_' || c == '-')

def goodPath (s : String) : Bool :=
  !s.isEmpty && !s.startsWith "-" &&
    s.toList.all (fun c => c != '\\' && c.toNat ≥ 32 && (c.toNat < 127 || c.toNat ≥ 160)) &&
    (s.splitOn "/").all (fun part => !part.isEmpty && part != "." && part != "..")

def distinct (xs : Names) := (HashSet.ofList xs).size == xs.length

/-- Kahn's algorithm over every component. Each pop consumes one vertex.
No ready vertex before the last pop means there is a cycle. -/
def acyclic (g : Graph) : Bool := Id.run do
  let index := reverseIndex g
  let mut remaining : HashMap String Nat := ∅
  let mut ready : Names := []
  for t in g do
    remaining := remaining.insert t.name t.deps.length
    if t.deps.isEmpty then ready := t.name :: ready
  for _ in g do
    let v :: tail := ready | return false
    ready := tail
    for u in users index v do
      let n := remaining.getD u 0 - 1
      remaining := remaining.insert u n
      if n == 0 then ready := u :: ready
  return true

def validate (g : Graph) (c a : Names) : Status := Id.run do
  let ids := HashSet.ofList (vertices g)
  if ids.size != g.length || !a.all ids.contains || !c.all goodPath then return .invalid
  let mut declared : HashSet String := ∅
  for t in g do
    if !goodName t.name || !distinct t.deps || !distinct t.inputs ||
        !t.deps.all ids.contains || !t.inputs.all goodPath then return .invalid
    for f in t.inputs do declared := declared.insert f
  if !acyclic g then return .invalid
  if !c.all declared.contains then return .unknown
  return .ready

def check (g : Graph) (c a : Names) := checkImpact (validate g c a) g c a

theorem check_proved {g : Graph} {c a : Names} :
    (check g c a).verdict = .proved ↔ validate g c a = .ready ∧ ImpactAllowed g c a := by
  unfold check
  constructor
  · intro ok
    have h := only_ready ok
    rw [h] at ok
    exact ⟨h,proved_policy.mp ok⟩
  · rintro ⟨h,ok⟩
    rw [h]
    exact proved_policy.mpr ok

end Sangulum
