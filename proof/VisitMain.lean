import Visit
open Visit

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected visit events")
  let base := "(n == 384 || n == 1536) && i < n"
  IO.println "ACSL-BEGIN"
  IO.println "/*@ assigns \\nothing;"
  for (label,cond,res) in [
    ("firstLocal",base ++ " && pass == 1 && side == 0","i"),
    ("firstRemote",base ++ " && pass == 1 && side == 1","n + (5*i + 1) % n"),
    ("secondLocal",base ++ " && pass == 2 && side == 0","2*n - 1 - i"),
    ("secondRemote",base ++ " && pass == 2 && side == 1","(7*i + 3) % n"),
    ("reject","!(" ++ base ++ " && (pass == 1 || pass == 2) && side <= 1)","4294967295")] do
    IO.println s!"    behavior {label}:\n      assumes {cond};\n      ensures \\result == {res};"
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [n,p,s,i] := (line.splitOn " ").mapM String.toNat? | throw (IO.userError "invalid event")
    IO.println (block n p s i)
