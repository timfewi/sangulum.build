import Sangulum

/-! Executable regressions for the record boundary. General proofs live in Sangulum. -/
open Sangulum

def policy : Obligation := ⟨["x"], ["a","b"]⟩
def initial : Graph := [⟨"a",["x"],[]⟩,⟨"b",[],[]⟩]
def edge : Edge := ⟨"b","a"⟩
def trusted : Claim := ⟨initial, candidateFor initial edge, "add_dependency",edge,policy⟩
def supplied := recompute trusted
def narrow := { trusted with rule := { policy with allowed := ["a"] } }
def repeated := { trusted with base := trusted.candidate }
def cyclic := { repeated with edge := ⟨"a","b"⟩, candidate := candidateFor repeated.base ⟨"a","b"⟩ }
def unknown := { trusted with rule := { policy with changed := ["other"] } }

#guard verifyRecord trusted supplied == .proved
#guard verifyRecord repeated (recompute repeated) == .proved
#guard verifyRecord repeated supplied == .invalid
#guard verifyRecord trusted { supplied with version := 2 } == .invalid
#guard verifyRecord trusted { supplied with after := supplied.before } == .invalid
#guard verifyRecord narrow (recompute narrow) == .refuted
#guard verifyRecord narrow supplied == .invalid
#guard verifyRecord unknown (recompute unknown) == .unknown
#guard verifyRecord cyclic (recompute cyclic) == .invalid
#guard verifyRecord { trusted with candidate := initial } supplied == .invalid
#guard verifyRecord { trusted with op := "remove_dependency" } supplied == .invalid

-- Mathematical reachability is total on cycles even though validation rejects them.
#guard computeImpact cyclic.candidate ["x"] == ["a","b"]
#guard check cyclic.candidate ["x"] ["a","b"] == ⟨.invalid, [], []⟩
