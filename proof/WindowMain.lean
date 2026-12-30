import Window
open Window
def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected window events")
  let small := "36*f + 72*x + 3*l"
  let large := "144*f + 288*x + 3*l"
  let gate := "f > 0 && x > 0 && l > 0"
  let a := "n == 384 && " ++ gate ++ " && " ++ small ++ " <= t"
  let b := "n == 1536 && " ++ gate ++ " && " ++ large ++ " <= t"
  IO.println "ACSL-BEGIN"
  IO.println "/*@ assigns \\nothing;"
  for (label,cond,res) in [("small",a,small),("large",b,large),("reject","!((" ++ a ++ ") || (" ++ b ++ "))","0")] do
    IO.println s!"    behavior {label}:\n      assumes {cond};\n      ensures \\result == {res};"
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [n,f,x,l,t] := (line.splitOn " ").mapM String.toNat? | throw (IO.userError "invalid event")
    IO.println (deadline n f x l t)
