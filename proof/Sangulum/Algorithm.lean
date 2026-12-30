import Sangulum.Model

namespace Sangulum
open Std

/-- Predecessor chains share their tails. -/
structure Route where
  tip : String
  prior : Names
  deriving DecidableEq, Repr

def root (v : String) : Route := ⟨v, []⟩
def Route.extend (p : Route) (u : String) : Route := ⟨u, p.tip :: p.prior⟩
def Route.path (p : Route) := (p.tip :: p.prior).reverse

@[simp] theorem path_root (v : String) : (root v).path = [v] := rfl
@[simp] theorem path_extend (p : Route) (u : String) :
    (p.extend u).path = p.path ++ [u] := by simp [Route.path, Route.extend]

inductive Walk (g : Graph) (c : Names) : Route → Prop
  | start {v} : Owner g c v → Walk g c (root v)
  | step {p u} : Walk g c p → Consumer g p.tip u → Walk g c (p.extend u)

def Shortlex (p q : Route) :=
  p.path.length < q.path.length ∨
    (p.path.length = q.path.length ∧ p.path ≤ q.path)

def layer (ps : List Route) := ps.mergeSort (fun p q => decide (p.path ≤ q.path))

abbrev Index := HashMap String Names

def users (i : Index) (v : String) := i[v]?.getD []

def indexEdges (edges : List (String × String)) :=
  edges.foldl (fun (i : Index) e => i.insert e.2 (e.1 :: users i e.2)) (∅ : Index)

def reverseIndex (g : Graph) :=
  indexEdges (g.flatMap fun t => t.deps.map fun v => (t.name, v))

def seeds (g : Graph) (c : Names) : List Route :=
  let files := HashSet.ofList c
  (g.filter fun t => t.inputs.any (fun f => files.contains f)).map fun t => root t.name

theorem erase_decreases {s : HashSet String} {v : String} (h : v ∈ s) :
    (s.erase v).size < s.size := by
  have pos := HashSet.isEmpty_eq_false_iff_exists_mem.mpr ⟨_, h⟩
  simp [HashSet.isEmpty_eq_size_eq_zero] at pos
  rw [HashSet.size_erase, ite_eq_left h]
  omega

/-- Accumulate the next layer in reverse FIFO order. Only siblings need sorting. -/
def children (i : Index) (p : Route) :=
  (((users i p.tip).mergeSort (fun a b => decide (a ≤ b))).map p.extend).reverse

/-- Settle each endpoint once. Only fresh endpoints generate the next layer.
Repeated offers within a layer are discarded in whole-path order. -/
def search (i : Index) (free : HashSet String) (now later done : List Route) : List Route :=
  match now, later with
  | [], [] => done.reverse
  | [], q :: qs => search i free (q :: qs).reverse [] done
  | p :: ps, next =>
    if _h : p.tip ∈ free then
      search i (free.erase p.tip) ps (children i p ++ next) (p :: done)
    else search i free ps next done
termination_by (free.size, later.length, now.length)
decreasing_by
  · simp_wf
    decreasing_tactic
  · exact Prod.Lex.left _ _ (erase_decreases _h)
  · decreasing_tactic

/-- Finite evaluation traces for the queue machine. The last argument is
the output at the halt state. No acyclicity hypothesis enters this relation. -/
inductive Execution (i : Index) :
    HashSet String → List Route → List Route → List Route → List Route → Prop
  | halt {free done} : Execution i free [] [] done done.reverse
  | advance {free done q qs out} :
      Execution i free (q :: qs).reverse [] done out → Execution i free [] (q :: qs) done out
  | settle {free done p ps next out} : p.tip ∈ free →
      Execution i (free.erase p.tip) ps (children i p ++ next) (p :: done) out →
      Execution i free (p :: ps) next done out
  | skip {free done p ps next out} : p.tip ∉ free →
      Execution i free ps next done out → Execution i free (p :: ps) next done out

theorem search_terminates (i : Index) (free : HashSet String) (now later done : List Route) :
    Execution i free now later done (search i free now later done) := by
  induction free, now, later, done using search.induct i with
  | case1 => rw [search.eq_1]; exact .halt
  | case2 _ _ _ _ ih => rw [search.eq_2]; exact .advance ih
  | case3 _ _ _ _ _ h ih => rw [search.eq_3, dite_eq_left h]; exact .settle h ih
  | case4 _ _ _ _ _ h ih => rw [search.eq_3, dite_eq_right h]; exact .skip h ih

def routes (g : Graph) (c : Names) :=
  search (reverseIndex g) (HashSet.ofList (vertices g)) (layer (seeds g c)) [] []

def names (ps : List Route) := (ps.map Route.tip).mergeSort (fun x y => decide (x ≤ y))
def computeImpact (g : Graph) (c : Names) := names (routes g c)

end Sangulum
