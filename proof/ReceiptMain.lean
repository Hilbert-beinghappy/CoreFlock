import Receipt
open Receipt

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected receipt events")
  let common := String.intercalate " && " [
    "v.ref != 0","v.completed == v.ref","v.io == 1","v.live == 1","v.source == 1",
    "v.cursor < v.finish","v.finish <= v.total","v.total <= 2097152",
    "v.count <= 16384","v.count == v.finish - v.cursor"]
  let moreCond := "(" ++ common ++ " && v.finish < v.total && v.digest == 0)"
  let readyCond := "(" ++ common ++ " && v.finish == v.total && v.digest == 1)"
  IO.println "ACSL-BEGIN"
  IO.println "/*@ assigns \\nothing;"
  for (label,g,n) in [("more",moreCond,1),("ready",readyCond,2),
        ("deny","!(" ++ moreCond ++ " || " ++ readyCond ++ ")",0)] do
    IO.println s!"    behavior {label}:\n      assumes {g};\n      ensures \\result == {n};"
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [a,b,c,d,e,f,g,h,i,j] := (line.splitOn " ").mapM String.toNat? |
      throw (IO.userError "invalid receipt")
    IO.println (decideRead ⟨a,b,c,d,e,f,g,h,i,j⟩)
