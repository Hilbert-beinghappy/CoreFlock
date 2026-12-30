import Decision
open Decision
def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected decision events")
  let ok := "(g > 0 && i > 0 && g == h && i == j && s >= 1 && s <= 4 && e >= 1 && (e <= s || e == 4))"
  let change := "(s == e && e < 4)"
  IO.println "ACSL-BEGIN"
  IO.println "/*@ assigns \\nothing;"
  for (label,cond,res) in [("advance",ok ++ " && " ++ change,"s+1"),
                           ("retain",ok ++ " && !" ++ change,"s"),
                           ("freeze","!" ++ ok,"0")] do
    IO.println s!"    behavior {label}:\n      assumes {cond};\n      ensures \\result == {res};"
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [g,i,h,j,s,e] := (line.splitOn " ").mapM String.toNat? | throw (IO.userError "invalid event")
    IO.println (step g i h j s e)
