import Sangulum.Verdict

namespace Sangulum

/-- Walk is generated solely by a singleton owner and appending a consumer.
The path exposed to the caller is in forward order. -/
def Violation (g : Graph) (c a xs : Names) :=
  ∃ p, Walk g c p ∧ p.tip ∉ a ∧ xs = p.path

variable {g : Graph} {a c xs : Names} {p q : Route} {s : Status}

theorem singleton_violation {v : String} (h : Owner g c v) (bad : v ∉ a) :
    Violation g c a [v] := ⟨root v, .start h, bad, rfl⟩

theorem violation_nonempty (h : Violation g c a xs) : xs ≠ [] := by
  obtain ⟨p,_,_,rfl⟩ := h
  simp [Route.path]

theorem violation_internal (h : Violation g c a xs) : xs ⊆ vertices g := by
  obtain ⟨p,hp,out,rfl⟩ := h
  clear out
  induction hp with
  | start h => simpa using h.vertex
  | step _ e ih =>
    rw [path_extend]
    exact List.append_subset.mpr ⟨ih, by simpa using e.vertex⟩

/-- Local coverage lifts to arbitrary walks, including walks with repeated vertices. -/
theorem best_to_endpoint (h : Walk g c p) : Covers (routes g c) p := by
  induction h with
  | start h => exact (routes_correct g c).owners _ h
  | @step p u _ e ih =>
    obtain ⟨q,hq,eq,l⟩ := ih
    obtain ⟨r,hr,er,lr⟩ := (routes_correct g c).edges q hq u (eq.symm ▸ e)
    exact ⟨r,hr,er,lr.trans (l.extend u)⟩

theorem first_spec (h : firstOutside (routes g c) a = some p) :
    p ∈ routes g c ∧ p.tip ∉ a ∧ ∀ q ∈ routes g c, q.tip ∉ a → Shortlex p q := by
  unfold firstOutside at h
  obtain ⟨bad, before, after, eq, safe⟩ := List.find?_eq_some_iff_append.mp h
  refine ⟨by rw [eq]; simp, by simpa using bad, ?_⟩
  have ord := (routes_correct g c).sorted
  rw [eq, List.pairwise_append] at ord
  intro q hq outside
  rw [eq, List.mem_append, List.mem_cons] at hq
  rcases hq with hq|rfl|hq
  · exact (outside (by simpa using safe q hq)).elim
  · exact .refl _
  · exact (List.pairwise_cons.mp ord.2.1).1 _ hq

theorem refutation (bad : (checkImpact s g c a).verdict = .refuted) :
    ∃ p, firstOutside (routes g c) a = some p ∧ (checkImpact s g c a).path = p.path := by
  cases s with
  | invalid | unknown => contradiction
  | ready =>
    cases h : firstOutside (routes g c) a with
    | none => simp [checkImpact, h] at bad
    | some p => exact ⟨p, rfl, by simp [checkImpact, h]⟩

theorem witness_exists (bad : (checkImpact s g c a).verdict = .refuted) :
    Violation g c a (checkImpact s g c a).path := by
  obtain ⟨p,h,eq⟩ := refutation bad
  obtain ⟨hp,out,_⟩ := first_spec h
  exact ⟨p,(routes_correct g c).valid p hp,out,eq⟩

theorem witness_valid (h : (checkImpact s g c a).path ≠ []) :
    Violation g c a (checkImpact s g c a).path := by
  apply witness_exists
  cases s with
  | invalid | unknown => exact (h rfl).elim
  | ready =>
    simp only [checkImpact] at *
    split <;> simp_all

theorem no_violation (ok : (checkImpact s g c a).verdict = .proved) :
    ¬ Violation g c a xs := by
  obtain rfl := only_ready ok
  rintro ⟨_,h,out,_⟩
  exact out (proved_policy.mp ok _ h.affected)

theorem best_violation (bad : (checkImpact s g c a).verdict = .refuted)
    (other : Violation g c a xs) :
    (checkImpact s g c a).path.length < xs.length ∨
    ((checkImpact s g c a).path.length = xs.length ∧ (checkImpact s g c a).path ≤ xs) := by
  obtain ⟨p,h,eq⟩ := refutation bad
  obtain ⟨r,hr,out,rfl⟩ := other
  obtain ⟨q,hq,tip,l⟩ := best_to_endpoint hr
  rw [eq]
  exact ((first_spec h).2.2 q hq (by rw [tip]; exact out)).trans l

theorem shortest (bad : (checkImpact s g c a).verdict = .refuted)
    (other : Violation g c a xs) : (checkImpact s g c a).path.length ≤ xs.length := by
  have h := best_violation bad other
  omega

theorem canonical (bad : (checkImpact s g c a).verdict = .refuted)
    (other : Violation g c a xs) (tie : (checkImpact s g c a).path.length = xs.length) :
    (checkImpact s g c a).path ≤ xs :=
  ((best_violation bad other).resolve_left (by omega)).2

theorem walk_reordered {k : Graph} (h : Reordered g k) (w : Walk g c p) : Walk k c p := by
  induction w with
  | start own =>
    obtain ⟨t,ht,eq,f,hf,hc⟩ := own
    obtain ⟨s,hs,n,i,_⟩ := h t ht
    exact .start ⟨s,hs,n.symm.trans eq,f,i.mem_iff.mp hf,hc⟩
  | step _ e ih =>
    obtain ⟨t,ht,eq,dep⟩ := e
    obtain ⟨s,hs,n,_,d⟩ := h t ht
    exact .step ih ⟨s,hs,n.symm.trans eq,d.mem_iff.mp dep⟩

theorem witness_order {k : Graph} (h : Reordered g k) (back : Reordered k g) :
    (checkImpact .ready g c a).path = (checkImpact .ready k c a).path := by
  by_cases ok : (checkImpact .ready g c a).verdict = .refuted
  · have other : (checkImpact .ready k c a).verdict = .refuted := by
      rw [refuted_iff] at ok ⊢
      simpa only [← impact_exact, declaration_order h back] using ok
    obtain ⟨p,hp,bp,ep⟩ := witness_exists ok
    obtain ⟨q,hq,bq,eq⟩ := witness_exists other
    have left : Violation g c a (checkImpact .ready k c a).path := ⟨q,walk_reordered back hq,bq,eq⟩
    have right : Violation k c a (checkImpact .ready g c a).path := ⟨p,walk_reordered h hp,bp,ep⟩
    have tie := Nat.le_antisymm (shortest ok left) (shortest other right)
    exact Std.le_antisymm (canonical ok left tie) (canonical other right tie.symm)
  · have other : (checkImpact .ready k c a).verdict ≠ .refuted := by
      simp only [Ne, refuted_iff] at ok ⊢
      simpa only [← impact_exact, declaration_order h back] using ok
    simp only [checkImpact] at *
    split at ok <;> split at other <;> simp_all

end Sangulum
