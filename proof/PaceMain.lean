import Pace
open Pace

def terminal := "(stop != 0 || tick >= 7200000 || s->ctrl > 7200000 || s->data > 7200000)"
def ctl := "(lane == 0 && 0 < bytes && bytes <= 1024 && s->ctrl <= tick)"
def dat := "(lane == 1 && 0 < bytes && bytes <= 16384 && s->data <= tick)"

def emit : Branch → String
  | .terminal => "    behavior terminal:\n      assumes " ++ terminal ++ ";\n      assigns s->ctrl, s->data;\n      ensures \\result == 2 && s->ctrl == 7200001 && s->data == 7200001;"
  | .control => "    behavior control:\n      assumes !" ++ terminal ++ " && " ++ ctl ++ ";\n      assigns s->ctrl;\n      ensures \\result == 1 && s->ctrl == tick + 1 && s->data == \\old(s->data);"
  | .payload => "    behavior payload:\n      assumes !" ++ terminal ++ " && " ++ dat ++ ";\n      assigns s->data;\n      ensures \\result == 1 && s->data == tick + 1 && s->ctrl == \\old(s->ctrl);"
  | .deny => "    behavior deny:\n      assumes !" ++ terminal ++ " && !" ++ ctl ++ " && !" ++ dat ++ ";\n      assigns \\nothing;\n      ensures \\result == 0 && s->ctrl == \\old(s->ctrl) && s->data == \\old(s->data);"

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected pace events")
  IO.println "ACSL-BEGIN"
  IO.println "/*@ requires \\valid(s);\n    requires \\initialized(s);\n    assigns s->ctrl, s->data;"
  for b in clauses do IO.println (emit b)
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [c,d,t,l,n,r] := (line.splitOn " ").mapM String.toNat?
      | throw (IO.userError "invalid pace event")
    let (code,out) := step ⟨c,d⟩ ⟨t,l,n,r⟩
    IO.println s!"{code} {out.ctrl} {out.data}"
