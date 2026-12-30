import Lane
open Lane
def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected lane events")
  let halt := "(k != 1 || t > 21600000 || c == 0 || e+c >= t || r != 0 || next > t)"
  let ok := "(next <= e && bytes > 0 && ((lane == 0 && bytes <= 1024) || (lane == 1 && bytes <= 16384)))"
  IO.println "ACSL-BEGIN"
  IO.println "/*@ assigns \\nothing;"
  for (label,cond,res) in [("stop",halt,"4294967295"),("send","!" ++ halt ++ " && " ++ ok,"e+1"),("wait","!" ++ halt ++ " && !" ++ ok,"0")] do
    IO.println s!"    behavior {label}:\n      assumes {cond};\n      ensures \\result == {res};"
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [k,t,e,c,r,n,l,b] := (line.splitOn " ").mapM String.toNat? | throw (IO.userError "invalid event")
    IO.println (reserve k t e c r n l b)
