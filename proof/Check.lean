import Sangulum
import Lean.Data.Json

open Sangulum Lean

deriving instance FromJson for Target

structure Reduced where
  targets : Graph
  deriving FromJson

structure Request where
  graph : Reduced
  changed : Names
  allowed_targets : Names
  deriving FromJson

def decode (text : String) : Except String Request := do
  fromJson? (← Json.parse text)

def respond (text : String) : IO UInt32 := do
  let result := match decode text with
    | .ok r => check r.graph.targets r.changed r.allowed_targets
    | .error _ => Impact.mk .invalid [] []
  let (label, code) : String × UInt32 := match result.verdict with
    | .proved => ("proved", 0)
    | .refuted => ("refuted", 1)
    | .unknown => ("unknown", 2)
    | .invalid => ("invalid", 2)
  IO.println (Json.mkObj [("verdict", toJson label), ("affected", toJson result.affected),
    ("path", toJson result.path)]).compress
  return code

def main (args : List String) : IO UInt32 := do
  let input ← IO.getStdin
  if args.isEmpty then return ← respond (← input.readToEnd)
  if args != ["--batch"] then
    IO.eprintln "usage: impact-check [--batch]"
    return 2
  let mut status : Option UInt32 := none
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    status := some (max (status.getD 0) (← respond line))
  return status.getD 2
