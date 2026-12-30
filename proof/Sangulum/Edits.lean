import Sangulum.Witness

namespace Sangulum

structure Edge where
  target : String
  dependency : String
  deriving DecidableEq, Repr

def addRow (e : Edge) (t : Target) : Target :=
  { t with deps := if t.name = e.target ∧ e.dependency ∉ t.deps then
      t.deps ++ [e.dependency] else t.deps }

def add (g : Graph) (e : Edge) := g.map (addRow e)

def applyAll (g : Graph) (es : List Edge) := es.foldl add g

variable {g : Graph} {e : Edge} {v u : String} {c : Names}

theorem add_idempotent (g : Graph) (e : Edge) : add (add g e) e = add g e := by
  unfold add
  rw [List.map_map]
  apply List.map_congr_left
  intro t _
  simp only [Function.comp_apply, addRow]
  split <;> simp_all

theorem unique_name {s t : Target} (h : (vertices g).Nodup) (hs : s ∈ g) (ht : t ∈ g)
    (eq : s.name = t.name) : s = t := by
  induction g with
  | nil => cases hs
  | cons x xs ih =>
    obtain ⟨fresh, rest⟩ := List.nodup_cons.mp h
    rcases List.mem_cons.mp hs with rfl|hsx <;> rcases List.mem_cons.mp ht with rfl|ht
    · rfl
    · exact (fresh (List.mem_map.mpr ⟨t,ht,eq.symm⟩)).elim
    · exact (fresh (List.mem_map.mpr ⟨s,hsx,eq⟩)).elim
    · exact ih rest hsx ht

theorem existing_noop (h : (vertices g).Nodup) (edge : DependsOn g e.target e.dependency) :
    add g e = g := by
  obtain ⟨t,ht,eq,dep⟩ := edge
  unfold add
  conv => rhs; rw [← List.map_id g]
  apply List.map_congr_left
  intro s hs
  have same : s.name = e.target → s = t := by
    intro he
    exact unique_name h hs ht (he.trans eq.symm)
  simp only [addRow]
  split
  · grind
  · rfl

theorem add_edge : DependsOn (add g e) u v ↔ DependsOn g u v ∨
    (u ∈ vertices g ∧ u = e.target ∧ v = e.dependency) := by
  simp only [DependsOn, add, vertices, List.mem_map, addRow]
  constructor
  · rintro ⟨_,⟨t,ht,rfl⟩,rfl,hv⟩
    split at hv
    · rcases List.mem_append.mp hv with h|h
      · exact .inl ⟨t,ht,rfl,h⟩
      · exact .inr ⟨⟨_,ht,rfl⟩,by grind,by simpa using h⟩
    · exact .inl ⟨t,ht,rfl,hv⟩
  · rintro (⟨t,ht,rfl,hv⟩|⟨⟨t,ht,rfl⟩,eq,rfl⟩)
    · exact ⟨_,⟨t,ht,rfl⟩,rfl,by split <;> simp [hv]⟩
    · exact ⟨_,⟨t,ht,rfl⟩,rfl,by split <;> simp_all⟩

theorem add_extends (g : Graph) (e : Edge) : Extends g (add g e) := by
  refine ⟨?_, ?_, fun _ _ h => add_edge.mpr (.inl h)⟩
  · simp [vertices, add, Function.comp_def, addRow]
  · intro c v
    constructor
    · rintro ⟨t,ht,eq,h⟩
      exact ⟨addRow e t,List.mem_map.mpr ⟨t,ht,rfl⟩,eq,h⟩
    · rintro ⟨t,ht,eq,h⟩
      obtain ⟨s,hs,rfl⟩ := List.mem_map.mp ht
      exact ⟨s,hs,eq,h⟩

theorem Extends.trans {k m : Graph} (a : Extends g k) (b : Extends k m) : Extends g m :=
  ⟨fun v => (a.same v).trans (b.same v), fun c v => (a.inputs c v).trans (b.inputs c v),
    fun u v h => b.edges u v (a.edges u v h)⟩

theorem all_extends (g : Graph) (es : List Edge) : Extends g (applyAll g es) := by
  induction es generalizing g with
  | nil => exact ⟨fun _ => Iff.rfl,fun _ _ => Iff.rfl,fun _ _ h => h⟩
  | cons e es ih => exact (add_extends _ e).trans (ih _)

theorem all_edges (es : List Edge) : DependsOn (applyAll g es) u v ↔
    DependsOn g u v ∨ (u ∈ vertices g ∧ Edge.mk u v ∈ es) := by
  induction es generalizing g with
  | nil => simp [applyAll]
  | cons e es ih =>
    change DependsOn (applyAll (add g e) es) u v ↔ _
    rw [ih, add_edge, ← (add_extends g e).same]
    cases e
    simp only [List.mem_cons, Edge.mk.injEq]
    grind

theorem additions_mono {l r : List Edge} (sub : l ⊆ r) :
    Extends (applyAll g l) (applyAll g r) := by
  refine ⟨fun v => ((all_extends g l).same v).symm.trans ((all_extends g r).same v),
    fun c v => ((all_extends g l).inputs c v).symm.trans ((all_extends g r).inputs c v), ?_⟩
  intro u v h
  rw [all_edges] at h ⊢
  exact h.imp_right fun h => ⟨h.1,sub h.2⟩

end Sangulum
