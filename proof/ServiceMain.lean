import Service
open Service

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected service events")
  let guardText := "v.phase >= 1 && v.phase <= 5 && v.event == v.phase && v.ref != 0 && v.observed == v.ref && v.control == 1 && v.data == 1 && v.live == 1 && v.evidence == 1"
  IO.println "ACSL-BEGIN"
  IO.println "/*@ assigns \\nothing;"
  for (label,g,n) in [("advance",guardText ++ " && v.phase < 5","v.phase + 1"),
        ("settle",guardText ++ " && v.phase == 5","2"),("stop","!(" ++ guardText ++ ")","0")] do
    IO.println s!"    behavior {label}:\n      assumes {g};\n      ensures \\result == {n};"
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [a,b,c,d,e,f,g,h] := (line.splitOn " ").mapM String.toNat? |
      throw (IO.userError "invalid event")
    IO.println (step ⟨a,b,c,d,e,f,g,h⟩)
