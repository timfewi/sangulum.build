import Std

namespace Sangulum

structure Target where
  name : String
  inputs : List String
  deps : List String
  deriving DecidableEq, Repr

abbrev Graph := List Target
abbrev Names := List String
abbrev Region := String → Prop

def vertices (g : Graph) := g.map Target.name

def DependsOn (g : Graph) (u v : String) : Prop :=
  ∃ t ∈ g, t.name = u ∧ v ∈ t.deps

def Consumer (g : Graph) (v u : String) := DependsOn g u v

def Owner (g : Graph) (c : Names) (v : String) : Prop :=
  ∃ t ∈ g, t.name = v ∧ ∃ f ∈ t.inputs, f ∈ c

inductive Reach (g : Graph) (d : String) : String → Prop
  | refl : Reach g d d
  | step {v u} : Reach g d v → Consumer g v u → Reach g d u

/-- Target sets are predicates. Seeds are restricted to declared vertices. -/
def closure (g : Graph) (s : Region) (u : String) : Prop :=
  ∃ d ∈ vertices g, s d ∧ Reach g d u

def Affected (g : Graph) (c : Names) := closure g (Owner g c)

def ImpactAllowed (g : Graph) (c a : Names) : Prop :=
  ∀ v, Affected g c v → v ∈ a

def Closed (g : Graph) (s : Region) := ∀ v u, s v → Consumer g v u → s u

def Phi (g : Graph) (c : Names) (s : Region) (u : String) :=
  Owner g c u ∨ ∃ v, s v ∧ Consumer g v u

variable {g : Graph} {c : Names} {v u : String}

theorem Owner.vertex (h : Owner g c v) : v ∈ vertices g := by
  obtain ⟨t, ht, he, _⟩ := h
  exact List.mem_map.mpr ⟨t, ht, he⟩

theorem Consumer.vertex (h : Consumer g v u) : u ∈ vertices g := by
  obtain ⟨t, ht, he, _⟩ := h
  exact List.mem_map.mpr ⟨t, ht, he⟩

theorem Owner.affected (h : Owner g c v) : Affected g c v :=
  ⟨v, h.vertex, h, .refl⟩

theorem closure_closed (s : Region) : Closed g (closure g s) := by
  rintro _ _ ⟨d, hd, hs, p⟩ e
  exact ⟨d, hd, hs, p.step e⟩

theorem closure_least {s r : Region} (start : ∀ v, v ∈ vertices g → s v → r v)
    (step : Closed g r) (h : closure g s u) : r u := by
  obtain ⟨d, hd, hs, p⟩ := h
  induction p with
  | refl => exact start d hd hs
  | step _ e ih => exact step _ _ ih e

theorem closure_idempotent (g : Graph) (s : Region) :
    closure g (closure g s) = closure g s := by
  funext x
  apply propext
  constructor
  · exact closure_least (fun _ _ h => h) (closure_closed s)
  · rintro ⟨d, hd, hs, p⟩
    exact ⟨d, hd, ⟨d, hd, hs, .refl⟩, p⟩

theorem phi_mono {s r : Region} (h : ∀ v, s v → r v) :
    Phi g c s u → Phi g c r u := by
  rintro (a | ⟨v, hv, e⟩)
  · exact .inl a
  · exact .inr ⟨v, h v hv, e⟩

theorem affected_fixed : Phi g c (Affected g c) = Affected g c := by
  funext x
  apply propext
  constructor
  · rintro (a | ⟨v, hv, e⟩)
    · exact a.affected
    · exact closure_closed _ _ _ hv e
  · rintro ⟨d, hd, hs, p⟩
    cases p with
    | refl => exact .inl hs
    | step p e => exact .inr ⟨_, ⟨d, hd, hs, p⟩, e⟩

theorem affected_least_fixed {s : Region} (fix : Phi g c s = s)
    (h : Affected g c u) : s u := by
  apply closure_least _ _ h
  · intro v _ hv
    exact fix ▸ (show Phi g c s v from .inl hv)
  · intro v w hv e
    exact fix ▸ (show Phi g c s w from .inr ⟨v, hv, e⟩)

end Sangulum
