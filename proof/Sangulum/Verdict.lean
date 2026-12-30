import Sangulum.Algebra

namespace Sangulum

inductive Verdict where
  | proved | refuted | invalid | unknown
  deriving DecidableEq, Repr

/-- Boundary supplied by validation. Ready also requires complete host information. -/
inductive Status where
  | ready | invalid | unknown
  deriving DecidableEq, Repr

structure Impact where
  verdict : Verdict
  affected : Names
  path : Names
  deriving DecidableEq, Repr

def firstOutside (ps : List Route) (a : Names) :=
  let allowed := Std.HashSet.ofList a
  ps.find? fun p => !allowed.contains p.tip

def checkImpact (status : Status) (g : Graph) (c a : Names) : Impact :=
  match status with
  | .invalid => ⟨.invalid, [], []⟩
  | .unknown => ⟨.unknown, [], []⟩
  | .ready =>
    let ps := routes g c
    match firstOutside ps a with
    | none => ⟨.proved, names ps, []⟩
    | some p => ⟨.refuted, names ps, p.path⟩

variable {g : Graph} {c a : Names} {s : Status}

theorem only_ready (h : (checkImpact s g c a).verdict = .proved) : s = .ready := by
  cases s <;> simp_all [checkImpact]

theorem reported_set : (checkImpact .ready g c a).affected = computeImpact g c := by
  unfold checkImpact computeImpact
  dsimp only
  split <;> rfl

theorem proved_iff : (checkImpact .ready g c a).verdict = .proved ↔
    computeImpact g c ⊆ a := by
  have none : firstOutside (routes g c) a = none ↔ computeImpact g c ⊆ a := by
    simp [firstOutside, List.find?_eq_none,
      List.subset_def, impact_mem]
  rw [← none]
  simp only [checkImpact]
  split <;> simp_all

theorem proved_policy : (checkImpact .ready g c a).verdict = .proved ↔
    ImpactAllowed g c a := by
  rw [proved_iff]
  simp only [List.subset_def, impact_exact, ImpactAllowed]

theorem refuted_iff : (checkImpact .ready g c a).verdict = .refuted ↔
    ∃ v, Affected g c v ∧ v ∉ a := by
  have diff : (checkImpact .ready g c a).verdict = .refuted ↔
      (checkImpact .ready g c a).verdict ≠ .proved := by
    simp only [checkImpact]
    split <;> simp
  rw [diff, Ne, proved_policy]
  simp [ImpactAllowed]

end Sangulum
