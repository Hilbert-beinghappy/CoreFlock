import Authority
open Authority
def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected authority events")
  let ok := "((p == 0 && k <= 1 && t <= 7200000) || (p == 1 && k == 1 && t <= 21600000)) && c > 0 && e + c < t && r == 0"
  IO.println "ACSL-BEGIN"
  IO.println "/*@ assigns \\nothing;"
  for (label,cond,res) in [("active",ok,"t-e-c"),("reject","!(" ++ ok ++ ")","0")] do
    IO.println s!"    behavior {label}:\n      assumes {cond};\n      ensures \\result == {res};"
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [p,k,t,e,c,r] := (line.splitOn " ").mapM String.toNat? | throw (IO.userError "invalid event")
    IO.println (remaining p k t e c r)
