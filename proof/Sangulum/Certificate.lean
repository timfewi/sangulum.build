import Sangulum.Edits
import Sangulum.Validation

namespace Sangulum

structure Obligation where
  changed : Names
  allowed : Names
  deriving DecidableEq, Repr

structure Claim where
  base : Graph
  candidate : Graph
  op : String
  edge : Edge
  rule : Obligation
  deriving DecidableEq, Repr

structure Certificate where
  version : Nat
  claim : Claim
  before : Impact
  after : Impact
  deriving DecidableEq, Repr

def evaluate (g : Graph) (r : Obligation) := checkImpact .ready g r.changed r.allowed

/-- Inputs to this layer are canonical. Only the dependency lists may need
sorting after applying the edit. -/
def candidateFor (g : Graph) (e : Edge) :=
  (add g e).map fun t => { t with deps := t.deps.mergeSort (fun x y => decide (x ≤ y)) }

def recompute (t : Claim) : Certificate :=
  ⟨1,t,evaluate t.base t.rule,evaluate t.candidate t.rule⟩

/-- Semantic record comparison. The host supplies both validation statuses
and the entire trusted claim independently of the submitted record. -/
def verify (baseStatus candidateStatus : Status) (t : Claim) (record : Certificate) : Verdict :=
  if baseStatus = .unknown then .unknown
  else if baseStatus = .ready ∧ t.op = "add_dependency" ∧
      t.edge.target ∈ vertices t.base ∧ t.edge.dependency ∈ vertices t.base ∧
      t.candidate = candidateFor t.base t.edge then
    if candidateStatus = .unknown then .unknown
    else if candidateStatus = .ready ∧ record = recompute t then (recompute t).after.verdict
    else .invalid
  else .invalid

def verifyRecord (t : Claim) (record : Certificate) : Verdict :=
  let status := fun g => validate g t.rule.changed t.rule.allowed
  verify (status t.base) (status t.candidate) t record

variable {g : Graph} {e : Edge} {a c : Names} {t : Claim} {r : Certificate}
  {b k : Status} {u v : String}

theorem candidate_edges : DependsOn (candidateFor g e) u v ↔ DependsOn (add g e) u v := by
  constructor
  · rintro ⟨s,hs,eq,dep⟩
    obtain ⟨x,hx,rfl⟩ := List.mem_map.mp hs
    exact ⟨x,hx,eq,List.mem_mergeSort.mp dep⟩
  · rintro ⟨x,hx,eq,dep⟩
    exact ⟨_,List.mem_map.mpr ⟨x,hx,rfl⟩,eq,List.mem_mergeSort.mpr dep⟩

theorem candidate_extends (g : Graph) (e : Edge) : Extends g (candidateFor g e) := by
  apply (add_extends g e).trans
  refine ⟨by simp [vertices,candidateFor,Function.comp_def],?_,
    fun _ _ h => candidate_edges.mpr h⟩
  intro c v
  constructor
  · rintro ⟨x,hx,eq,h⟩
    exact ⟨_,List.mem_map.mpr ⟨x,hx,rfl⟩,eq,h⟩
  · rintro ⟨s,hs,eq,h⟩
    obtain ⟨x,hx,rfl⟩ := List.mem_map.mp hs
    exact ⟨x,hx,eq,h⟩

theorem authorized_iff : verify b k t r = .proved ↔
    b = .ready ∧ k = .ready ∧ t.op = "add_dependency" ∧
    t.edge.target ∈ vertices t.base ∧ t.edge.dependency ∈ vertices t.base ∧
    t.candidate = candidateFor t.base t.edge ∧ r = recompute t ∧
    ImpactAllowed t.candidate t.rule.changed t.rule.allowed := by
  have after : (recompute t).after.verdict = .proved ↔
      ImpactAllowed t.candidate t.rule.changed t.rule.allowed := proved_policy
  unfold verify
  grind

theorem certificate_bound (ok : verify b k t r = .proved) :
    r.version = 1 ∧ r.claim = t ∧ r.claim.rule.changed = t.rule.changed ∧
    r.claim.rule.allowed = t.rule.allowed ∧ r.before = evaluate t.base t.rule ∧
    r.after = evaluate t.candidate t.rule := by
  obtain ⟨_,_,_,_,_,_,rfl,_⟩ := authorized_iff.mp ok
  exact ⟨rfl,rfl,rfl,rfl,rfl,rfl⟩

theorem verified_edit (ok : verify b k t r = .proved) :
    Extends t.base t.candidate ∧
    (DependsOn t.candidate u v ↔ DependsOn t.base u v ∨
      (u = t.edge.target ∧ v = t.edge.dependency)) := by
  obtain ⟨_,_,_,mem,_,eq,_⟩ := authorized_iff.mp ok
  rw [eq, candidate_edges, add_edge]
  exact ⟨candidate_extends _ _, by grind⟩

theorem certificate_sound (ok : verify b k t r = .proved) :
    ImpactAllowed t.candidate t.rule.changed t.rule.allowed := by
  obtain ⟨_,_,_,_,_,_,_,h⟩ := authorized_iff.mp ok
  exact h

theorem verify_record_sound (ok : verifyRecord t r = .proved) :
    ImpactAllowed t.candidate t.rule.changed t.rule.allowed ∧
    (check t.candidate t.rule.changed t.rule.allowed).verdict = .proved := by
  obtain ⟨_,valid,_,_,_,_,_,h⟩ := authorized_iff.mp ok
  exact ⟨h, check_proved.mpr ⟨valid,h⟩⟩

theorem refuted_denied (bad : (evaluate t.candidate t.rule).verdict = .refuted) :
    verify b k t r ≠ .proved := by
  intro ok
  have good := proved_policy.mpr (certificate_sound ok)
  unfold evaluate at bad
  simp [good] at bad

theorem closed_certificate {s : Region} (start : ∀ x, Owner g c x → s x)
    (step : Closed g s) (inside : ∀ x, s x → x ∈ a) : ImpactAllowed g c a :=
  fun x hx => inside x (minimal start step (complete hx))

theorem closed_not_exact :
    ∃ (graph : Graph) (files allowed : Names) (s : Region),
      (∀ x, Owner graph files x → s x) ∧ Closed graph s ∧
      (∀ x, s x → x ∈ allowed) ∧ (∃ x, s x ∧ x ∈ vertices graph ∧ ¬Affected graph files x) := by
  let graph : Graph := [⟨"owner",["x"],[]⟩, ⟨"extra",[],[]⟩]
  refine ⟨graph, ["x"], vertices graph, fun x => x ∈ vertices graph,
    fun _ h => h.vertex, fun _ _ _ e => e.vertex, fun _ h => h, "extra", by decide, by decide, ?_⟩
  rintro ⟨d,_,o,p⟩
  cases p with
  | refl => simp [Owner,graph] at o
  | step _ e => simp [Consumer,DependsOn,graph] at e

end Sangulum
