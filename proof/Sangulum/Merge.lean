import Sangulum.Certificate

namespace Sangulum

def merged (g : Graph) (left right : List Edge) := applyAll g (left ++ right)

theorem branches_in_merge (g : Graph) (left right : List Edge) (c : Names) :
    computeImpact (applyAll g left) c ⊆ computeImpact (merged g left right) c ∧
    computeImpact (applyAll g right) c ⊆ computeImpact (merged g left right) c :=
  ⟨dependency_mono (additions_mono (fun _ h => List.mem_append_left _ h)),
   dependency_mono (additions_mono (fun _ h => List.mem_append_right _ h))⟩

/-- Authorization component of replay after the host's structural checks. -/
def replay (base branch joint : Graph) (r : Obligation) : Bool :=
  [base, branch, joint].all fun g => (evaluate g r).verdict == .proved

theorem replay_iff {base branch joint : Graph} {r : Obligation} :
    replay base branch joint r = true ↔
      ImpactAllowed base r.changed r.allowed ∧ ImpactAllowed branch r.changed r.allowed ∧
      ImpactAllowed joint r.changed r.allowed := by
  simp [replay, evaluate, proved_policy]

theorem merge_authorized {g : Graph} {l r : List Edge} {a b : Obligation}
    (ok : replay g (applyAll g l) (merged g l r) a &&
          replay g (applyAll g r) (merged g l r) b) :
    ImpactAllowed (merged g l r) a.changed a.allowed ∧
    ImpactAllowed (merged g l r) b.changed b.allowed := by
  rw [Bool.and_eq_true, replay_iff, replay_iff] at ok
  exact ⟨ok.1.2.2,ok.2.2.2⟩

namespace Example

def base : Graph := [⟨"formatter",["src/formatter.blood"],[]⟩,
  ⟨"parser",[],[]⟩, ⟨"compiler",[],[]⟩]
def left : List Edge := [⟨"parser","formatter"⟩]
def right : List Edge := [⟨"compiler","parser"⟩]
def rule : Obligation := ⟨["src/formatter.blood"],["formatter","parser"]⟩
def joint := merged base left right

def rank (v : String) : Nat := if v = "formatter" then 0 else if v = "parser" then 1 else 2

theorem topological {u v : String} (e : DependsOn joint u v) : rank v < rank u := by
  rw [joint,merged,all_edges] at e
  simp [DependsOn,base,left,right,vertices] at e
  unfold rank
  grind

theorem acyclic {u v : String} (p : Reach joint u v) (back : DependsOn joint u v) : False := by
  have h : rank u ≤ rank v := by
    clear back
    induction p with
    | refl => exact Nat.le_refl _
    | step _ e ih => exact Nat.le_trans ih (Nat.le_of_lt (topological e))
  exact Nat.not_lt_of_ge h (topological back)

set_option maxRecDepth 8192 in
set_option maxHeartbeats 2000000 in
theorem counterexample :
    evaluate base rule = ⟨.proved,["formatter"],[]⟩ ∧
    evaluate (applyAll base left) rule = ⟨.proved,["formatter","parser"],[]⟩ ∧
    evaluate (applyAll base right) rule = ⟨.proved,["formatter"],[]⟩ ∧
    evaluate joint rule =
      ⟨.refuted,["compiler","formatter","parser"],["formatter","parser","compiler"]⟩ := by
  simp [evaluate,checkImpact,routes,seeds,rule,base,joint,merged,left,right,applyAll,
    add,addRow,vertices,layer,children,reverseIndex,indexEdges,users,firstOutside,
    search.eq_1,search.eq_2,search.eq_3,Std.HashSet.mem_erase,Std.HashSet.mem_ofList,
    Std.HashMap.getElem_insert,root,Route.extend,Route.path,names]
  all_goals cbv

end Example
end Sangulum
