import Trial
open Trial

def clause : Case → String × String × String
  | .done => ("done","a == 0 || a >= 7 || (a == 1 && f != 0)","0")
  | .unlock => ("unlock","a == 5 || (a == 4 && f == 0 && c != 0)","6")
  | .release => ("release","a == 6 || (a == 1 && f == 0 && c != 0) || (2 <= a && a <= 3 && (f != 0 || c != 0)) || (a == 4 && f != 0)","7")
  | .work => ("work","1 <= a && a <= 4 && f == 0 && c == 0","a + 1")

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected trial events")
  IO.println "ACSL-BEGIN"
  IO.println "/*@ assigns \\nothing;"
  for k in casesList do
    let (name,g,r) := clause k
    IO.println s!"    behavior {name}:\n      assumes {g};\n      ensures \\result == {r};"
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [a,f,c] := (line.splitOn " ").mapM String.toNat?
      | throw (IO.userError "invalid trial event")
    IO.println (advance a f c)
