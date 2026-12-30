import Sangulum.Algorithm

namespace Sangulum
open Std

variable {g : Graph} {c : Names} {p q r : Route} {u v : String}

theorem Shortlex.refl (p : Route) : Shortlex p p :=
  .inr ⟨rfl, List.le_refl _⟩

theorem Shortlex.trans (a : Shortlex p q) (b : Shortlex q r) : Shortlex p r := by
  rcases a with h|⟨h,l⟩ <;> rcases b with k|⟨k,m⟩
  · left; omega
  · left; omega
  · left; omega
  · exact .inr ⟨h.trans k, List.le_trans l m⟩

theorem Shortlex.extend (h : Shortlex p q) (v : String) :
    Shortlex (p.extend v) (q.extend v) := by
  simp only [Shortlex, path_extend, List.length_append, List.length_cons, List.length_nil]
  rcases h with h | ⟨h, l⟩
  · left; omega
  · exact .inr ⟨by omega, (List.append_right_le_iff_of_length_eq _ h).mpr l⟩

theorem Walk.vertex (h : Walk g c p) : p.tip ∈ vertices g := by
  cases h with
  | start a => exact a.vertex
  | step _ e => exact e.vertex

theorem Walk.affected (h : Walk g c p) : Affected g c p.tip := by
  induction h with
  | start a => exact a.affected
  | step _ e ih => exact closure_closed _ _ _ ih e

private theorem index_mem (es : List (String × String)) (i : Index) :
    u ∈ users (es.foldl (fun (j : Index) e => j.insert e.2 (e.1 :: users j e.2)) i) v ↔
      (u,v) ∈ es ∨ u ∈ users i v := by
  induction es generalizing i with
  | nil => simp
  | cons e es ih =>
    rcases e with ⟨a,b⟩
    rw [List.foldl_cons, ih]
    by_cases h : b = v
    · subst b
      simp [users, or_left_comm, or_assoc]
    · simp [users, HashMap.getElem?_insert, h, Ne.symm h]

theorem users_correct : u ∈ users (reverseIndex g) v ↔ Consumer g v u := by
  unfold reverseIndex indexEdges
  rw [index_mem]
  simp [users, Consumer, DependsOn, and_comm, and_assoc]

theorem seeds_correct : p ∈ seeds g c ↔ ∃ v, Owner g c v ∧ p = root v := by
  simp only [seeds, List.mem_map, List.mem_filter, List.any_eq_true,
    HashSet.contains_iff_mem, HashSet.mem_ofList, List.contains_iff_mem]
  constructor
  · rintro ⟨t, ⟨ht, hf⟩, rfl⟩
    exact ⟨_, ⟨t, ht, rfl, hf⟩, rfl⟩
  · rintro ⟨_, ⟨t, ht, rfl, hf⟩, rfl⟩
    exact ⟨t, ⟨ht, hf⟩, rfl⟩

@[simp] theorem mem_layer {ps : List Route} : p ∈ layer ps ↔ p ∈ ps :=
  List.mem_mergeSort

theorem layer_sorted (ps : List Route) (n : Nat)
    (len : ∀ p ∈ ps, p.path.length = n) : (layer ps).Pairwise Shortlex := by
  have h := List.pairwise_mergeSort (le := fun a b : Route => decide (a.path ≤ b.path))
    (by simp only [decide_eq_true_eq]; exact fun _ _ _ => List.le_trans)
    (by simp only [Bool.or_eq_true, decide_eq_true_eq]; exact fun _ _ => List.le_total _ _) ps
  apply h.imp_of_mem
  intro a b ha hb hab
  exact .inr ⟨(len a (mem_layer.mp ha)).trans (len b (mem_layer.mp hb)).symm,
    of_decide_eq_true hab⟩

theorem children_mem :
    q ∈ children (reverseIndex g) p ↔ ∃ v, Consumer g p.tip v ∧ p.extend v = q := by
  simp [children, users_correct]

theorem children_sorted (i : Index) (p : Route) :
    (children i p).Pairwise (fun a b => Shortlex b a) := by
  rw [children, List.pairwise_reverse, List.pairwise_map]
  have h := List.pairwise_mergeSort (le := fun x y : String => decide (x ≤ y))
    (by simp only [decide_eq_true_eq]; exact fun _ _ _ => Std.le_trans)
    (by simp only [Bool.or_eq_true, decide_eq_true_eq]; exact fun _ _ => Std.le_total)
    (users i p.tip)
  apply h.imp
  intro x y le
  right
  simp only [path_extend, List.length_append, List.length_cons, List.length_nil, true_and]
  apply List.append_left_le
  rw [List.cons_le_cons_iff]
  have xy := of_decide_eq_true le
  rcases Std.le_iff_lt_or_eq.mp xy with lt|eq
  · exact .inl lt
  · exact .inr ⟨eq,List.le_refl _⟩

/-- All children of a strictly earlier parent precede all children of a
later parent, even if their last names compare in the opposite order. -/
theorem parent_order (h : Shortlex p q) (ne : p.tip ≠ q.tip) (a b : String) :
    Shortlex (p.extend a) (q.extend b) := by
  simp only [Shortlex, path_extend, List.length_append, List.length_cons, List.length_nil]
  rcases h with shorter|⟨len,le⟩
  · left; omega
  · refine .inr ⟨by omega, List.le_of_lt ?_⟩
    apply (List.append_lt_append_iff_of_length_eq len).mpr
    left
    apply Std.lt_of_le_of_ne le
    intro eq
    exact ne (List.cons.inj (List.reverse_inj.mp eq)).1

/-- A settled route to the same endpoint is at least as good. -/
def Covers (out : List Route) (p : Route) :=
  ∃ q ∈ out, q.tip = p.tip ∧ Shortlex q p

def Offered (now later done : List Route) (p : Route) :=
  p ∈ now ∨ p ∈ later ∨ Covers done p

structure Result (g : Graph) (c : Names) (out : List Route) : Prop where
  valid : ∀ p ∈ out, Walk g c p
  unique : (out.map Route.tip).Nodup
  sorted : out.Pairwise Shortlex
  owners : ∀ v, Owner g c v → Covers out (root v)
  edges : ∀ p ∈ out, ∀ u, Consumer g p.tip u → Covers out (p.extend u)

/-- Every seed and every extension of a settled route is still pending or
has a better settled representative. This is local to the two frontiers. -/
private structure Inv (g : Graph) (c : Names) (free : HashSet String)
    (now later done : List Route) (n : Nat) : Prop where
  visited : ∀ v, v ∈ free ↔ v ∈ vertices g ∧ v ∉ done.map Route.tip
  valid : ∀ p ∈ done, Walk g c p
  unique : (done.map Route.tip).Nodup
  order : done.Pairwise (fun a b => Shortlex b a)
  small : ∀ p ∈ done, p.path.length ≤ n
  first : ∀ p ∈ done, ∀ q ∈ now, Shortlex p q
  sorted : now.Pairwise Shortlex
  current : ∀ p ∈ now, Walk g c p ∧ p.path.length = n
  future : ∀ p ∈ later, Walk g c p ∧ p.path.length = n+1
  queued : later.Pairwise (fun a b => Shortlex b a)
  parents : ∀ q ∈ later, ∃ p ∈ done, ∃ u, p.extend u = q
  owners : ∀ v, Owner g c v → Offered now later done (root v)
  edges : ∀ p ∈ done, ∀ u, Consumer g p.tip u → Offered now later done (p.extend u)

variable {free : HashSet String} {ps next done : List Route} {n : Nat}

private theorem Inv.advance (h : Inv g c free [] next done n) :
    Inv g c free next.reverse [] done (n+1) := by
  refine ⟨h.visited, h.valid, h.unique, h.order, ?_, ?_,
    List.pairwise_reverse.mpr h.queued, ?_, by simp, by simp, by simp, ?_, ?_⟩
  · exact fun p hp => Nat.le_succ_of_le (h.small p hp)
  · intro p hp q hq
    left
    rw [(h.future q (List.mem_reverse.mp hq)).2]
    exact Nat.lt_succ_of_le (h.small p hp)
  · exact fun p hp => h.future p (List.mem_reverse.mp hp)
  · simpa [Offered] using h.owners
  · simpa [Offered] using h.edges

private theorem Inv.skip (h : Inv g c free (p :: ps) next done n)
    (old : p.tip ∉ free) : Inv g c free ps next done n := by
  have seen : p.tip ∈ done.map Route.tip := by
    apply Classical.byContradiction; intro absent
    exact old ((h.visited _).mpr ⟨(h.current p (by simp)).1.vertex, absent⟩)
  obtain ⟨q, hq, eq⟩ := List.mem_map.mp seen
  have keep : ∀ r, Offered (p :: ps) next done r → Offered ps next done r := by
    intro r hr
    rcases hr with a|a
    · rcases List.mem_cons.mp a with rfl|a
      · exact .inr (.inr ⟨q, hq, eq, h.first q hq _ (by simp)⟩)
      · exact .inl a
    · exact .inr a
  exact ⟨h.visited, h.valid, h.unique, h.order, h.small,
    fun a ha b hb => h.first a ha b (.tail _ hb), h.sorted.tail,
    fun a ha => h.current a (.tail _ ha), h.future, h.queued, h.parents,
    fun v hv => keep _ (h.owners v hv), fun a ha b e => keep _ (h.edges a ha b e)⟩

private theorem Inv.settle (h : Inv g c free (p :: ps) next done n)
    (fresh : p.tip ∈ free) :
    Inv g c (free.erase p.tip) ps (children (reverseIndex g) p ++ next)
      (p :: done) n := by
  obtain ⟨walk, len⟩ := h.current p (by simp)
  have keep : ∀ r, Offered (p :: ps) next done r →
      Offered ps (children (reverseIndex g) p ++ next) (p :: done) r := by
    intro r hr
    rcases hr with a | b | ⟨q,hq,eq,l⟩
    · rcases List.mem_cons.mp a with rfl|a
      · exact .inr (.inr ⟨_, .head _, rfl, .refl _⟩)
      · exact .inl a
    · exact .inr (.inl (List.mem_append_right _ b))
    · exact .inr (.inr ⟨_, .tail _ hq, eq, l⟩)
  refine ⟨?_, ?_, List.nodup_cons.mpr ⟨((h.visited _).mp fresh).2, h.unique⟩,
    List.pairwise_cons.mpr ⟨fun a ha => h.first a ha p (.head _), h.order⟩, ?_, ?_,
    h.sorted.tail, fun a ha => h.current a (.tail _ ha), ?_, ?_, ?_,
    fun v hv => keep _ (h.owners v hv), ?_⟩
  · intro v
    simp only [HashSet.mem_erase, h.visited, List.map_cons, List.mem_cons, beq_eq_false_iff_ne]
    grind
  · intro a ha
    rcases List.mem_cons.mp ha with rfl|ha
    · exact walk
    · exact h.valid _ ha
  · intro a ha
    rcases List.mem_cons.mp ha with rfl|ha
    · omega
    · exact h.small _ ha
  · intro a ha b hb
    rcases List.mem_cons.mp ha with rfl|ha
    · exact (List.pairwise_cons.mp h.sorted).1 b hb
    · exact h.first _ ha _ (.tail _ hb)
  · intro a ha
    rcases List.mem_append.mp ha with ha|ha
    · obtain ⟨v,hv,rfl⟩ := children_mem.mp ha
      exact ⟨walk.step hv, by simp [len]⟩
    · exact h.future _ ha
  · refine List.pairwise_append.mpr ⟨children_sorted _ _,h.queued,?_⟩
    intro a ha b hb
    obtain ⟨v,_,rfl⟩ := children_mem.mp ha
    obtain ⟨q,hq,u,rfl⟩ := h.parents b hb
    apply parent_order (h.first q hq p (.head _))
    exact fun eq => ((h.visited _).mp fresh).2 (List.mem_map.mpr ⟨q,hq,eq⟩)
  · intro a ha
    rcases List.mem_append.mp ha with ha|ha
    · obtain ⟨v,_,rfl⟩ := children_mem.mp ha
      exact ⟨p,.head _,v,rfl⟩
    · obtain ⟨q,hq,u,eq⟩ := h.parents a ha
      exact ⟨q,.tail _ hq,u,eq⟩
  · intro a ha u e
    rcases List.mem_cons.mp ha with rfl|ha
    · exact .inr (.inl (List.mem_append_left _ (children_mem.mpr ⟨u,e,rfl⟩)))
    · exact keep _ (h.edges _ ha _ e)

private theorem search_correct (h : Inv g c free ps next done n) :
    Result g c (search (reverseIndex g) free ps next done) := by
  induction free, ps, next, done using search.induct (reverseIndex g) generalizing n with
  | case1 free done =>
    rw [search.eq_1]
    refine ⟨?_, ?_, List.pairwise_reverse.mpr h.order, ?_, ?_⟩
    · simpa using h.valid
    · rw [List.map_reverse]; exact List.pairwise_reverse.mpr (h.unique.imp (fun e => Ne.symm e))
    · simpa [Offered, Covers] using h.owners
    · simpa [Offered, Covers] using h.edges
  | case2 _ _ _ _ ih => rw [search.eq_2]; exact ih h.advance
  | case3 _ _ _ _ _ fresh ih =>
    rw [search.eq_3, dite_eq_left fresh]
    exact ih (h.settle fresh)
  | case4 _ _ _ _ _ old ih =>
    rw [search.eq_3, dite_eq_right old]
    exact ih (h.skip old)

theorem routes_correct (g : Graph) (c : Names) : Result g c (routes g c) := by
  have start : ∀ p ∈ seeds g c, Walk g c p ∧ p.path.length = 1 := by
    intro p hp
    obtain ⟨_, h, rfl⟩ := seeds_correct.mp hp
    exact ⟨.start h, rfl⟩
  apply search_correct (n := 1)
  exact ⟨by simp [HashSet.mem_ofList], by simp, by simp, by simp, by simp, by simp,
    layer_sorted _ _ (fun p hp => (start p hp).2), fun p hp => start p (mem_layer.mp hp),
    by simp, by simp, by simp, fun v h => .inl (mem_layer.mpr (seeds_correct.mpr ⟨v,h,rfl⟩)), by simp⟩

theorem impact_mem : v ∈ computeImpact g c ↔ ∃ p ∈ routes g c, p.tip = v := by
  simp [computeImpact, names]

theorem impact_unique (g : Graph) (c : Names) : (computeImpact g c).Nodup :=
  (List.mergeSort_perm _ _).nodup_iff.mpr (routes_correct g c).unique

theorem direct (h : Owner g c v) : v ∈ computeImpact g c := by
  obtain ⟨p,hp,e,_⟩ := (routes_correct g c).owners v h
  exact impact_mem.mpr ⟨p,hp,e⟩

theorem consumer_closed (h : v ∈ computeImpact g c) (e : DependsOn g u v) :
    u ∈ computeImpact g c := by
  obtain ⟨p,hp,rfl⟩ := impact_mem.mp h
  obtain ⟨q,hq,eq,_⟩ := (routes_correct g c).edges p hp u e
  exact impact_mem.mpr ⟨q,hq,eq⟩

theorem sound (h : v ∈ computeImpact g c) : Affected g c v := by
  obtain ⟨p,hp,rfl⟩ := impact_mem.mp h
  exact ((routes_correct g c).valid p hp).affected

theorem complete (h : Affected g c v) : v ∈ computeImpact g c :=
  closure_least (r := fun x => x ∈ computeImpact g c)
    (fun _ _ => direct) (fun _ _ => consumer_closed) h

theorem impact_exact : v ∈ computeImpact g c ↔ Affected g c v := ⟨sound, complete⟩

theorem minimal {s : Region} (start : ∀ x, Owner g c x → s x) (step : Closed g s)
    (h : v ∈ computeImpact g c) : s v :=
  closure_least (fun x _ => start x) step (sound h)

end Sangulum
