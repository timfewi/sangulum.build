import Sangulum.Correctness

namespace Sangulum

variable {g k : Graph} {a b c d : Names} {v : String}

theorem changed_mono (h : c ⊆ d) : computeImpact g c ⊆ computeImpact g d := by
  intro u hu
  apply minimal (s := fun x => x ∈ computeImpact g d) _ (fun _ _ => consumer_closed) hu
  rintro x ⟨t,ht,eq,f,hf,hc⟩
  exact direct ⟨t,ht,eq,f,hf,h hc⟩

/-- Only edge additions on the same universe and file incidences. -/
structure Extends (g k : Graph) : Prop where
  same : ∀ v, v ∈ vertices g ↔ v ∈ vertices k
  inputs : ∀ c v, Owner g c v ↔ Owner k c v
  edges : ∀ u v, DependsOn g u v → DependsOn k u v

theorem dependency_mono (h : Extends g k) : computeImpact g c ⊆ computeImpact k c := by
  intro u hu
  exact minimal (s := fun x => x ∈ computeImpact k c)
    (fun x hx => direct ((h.inputs c x).mp hx))
    (fun x y hx e => consumer_closed hx (h.edges y x e)) hu

theorem empty_changes (g : Graph) : computeImpact g [] = [] := by
  apply List.eq_nil_iff_forall_not_mem.mpr
  intro u h
  obtain ⟨_,_,⟨_,_,_,_,_,bad⟩,_⟩ := sound h
  cases bad

/-- Concatenation represents file union. Equality is extensional on targets. -/
theorem union_impact : v ∈ computeImpact g (c ++ d) ↔
    v ∈ computeImpact g c ∨ v ∈ computeImpact g d := by
  simp only [impact_exact]
  constructor
  · rintro ⟨x,hx,⟨t,ht,eq,f,hf,h⟩,p⟩
    rcases List.mem_append.mp h with h|h
    · exact .inl ⟨x,hx,⟨t,ht,eq,f,hf,h⟩,p⟩
    · exact .inr ⟨x,hx,⟨t,ht,eq,f,hf,h⟩,p⟩
  · rintro (⟨x,hx,⟨t,ht,eq,f,hf,h⟩,p⟩|⟨x,hx,⟨t,ht,eq,f,hf,h⟩,p⟩)
    · exact ⟨x,hx,⟨t,ht,eq,f,hf,List.mem_append_left _ h⟩,p⟩
    · exact ⟨x,hx,⟨t,ht,eq,f,hf,List.mem_append_right _ h⟩,p⟩

theorem impact_sorted (g : Graph) (c : Names) :
    (computeImpact g c).Pairwise (· ≤ ·) := by
  have h := List.pairwise_mergeSort (le := fun x y : String => decide (x ≤ y))
    (by simp only [decide_eq_true_eq]; exact fun _ _ _ => Std.le_trans)
    (by simp only [Bool.or_eq_true, decide_eq_true_eq]; exact fun _ _ => Std.le_total)
    ((routes g c).map Route.tip)
  simp only [decide_eq_true_eq] at h; exact h

theorem impact_ext (h : ∀ x, Affected g c x ↔ Affected k d x) :
    computeImpact g c = computeImpact k d :=
  List.Perm.eq_of_pairwise (fun _ _ _ _ => Std.le_antisymm)
    (impact_sorted g c) (impact_sorted k d)
    ((List.perm_ext_iff_of_nodup (impact_unique _ _) (impact_unique _ _)).mpr
      (fun x => impact_exact.trans ((h x).trans impact_exact.symm)))

def Matches (s t : Target) : Prop :=
  s.name = t.name ∧ s.inputs.Perm t.inputs ∧ s.deps.Perm t.deps

/-- Match rows in both directions. Each row may permute its own declarations. -/
def Reordered (g k : Graph) := ∀ t ∈ g, ∃ s ∈ k, Matches t s

theorem reorder_subset (h : Reordered g k) : computeImpact g c ⊆ computeImpact k c := by
  intro v hv
  apply minimal (s := fun x => x ∈ computeImpact k c) _ _ hv
  · rintro _ ⟨t,ht,rfl,f,hf,hc⟩
    obtain ⟨s,hs,eq,hi,_⟩ := h t ht
    exact direct ⟨s,hs,eq.symm,f,hi.mem_iff.mp hf,hc⟩
  · rintro x _ hx ⟨t,ht,rfl,e⟩
    obtain ⟨s,hs,eq,_,hd⟩ := h t ht
    exact consumer_closed hx ⟨s,hs,eq.symm,hd.mem_iff.mp e⟩

theorem declaration_order (h : Reordered g k) (back : Reordered k g) :
    computeImpact g c = computeImpact k c := by
  apply impact_ext
  intro x
  rw [← impact_exact, ← impact_exact]
  exact ⟨fun hx => reorder_subset h hx, fun hx => reorder_subset back hx⟩

theorem target_permutation (h : g.Perm k) : computeImpact g c = computeImpact k c :=
  declaration_order (fun t ht => ⟨t,h.mem_iff.mp ht,rfl,.refl _,.refl _⟩)
    (fun t ht => ⟨t,h.mem_iff.mpr ht,rfl,.refl _,.refl _⟩)

theorem policy_mono (h : a ⊆ b) (ok : ImpactAllowed g c a) : ImpactAllowed g c b :=
  fun x hx => h (ok x hx)

end Sangulum
