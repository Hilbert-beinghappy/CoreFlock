import Touch
open Touch

def initial (k : Nat) : Nat := if k == 0 then 17 else if k == 4096 then 34 else 51

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected touch events")
  let ok := "(0 < pages && pages <= 200704 && tag <= 255)"
  IO.println "ACSL-BEGIN"
  IO.println ("/*@ requires " ++ ok ++ " ==> \\valid(p+(0..4096*pages-1));")
  IO.println ("    requires " ++ ok ++ " ==> \\initialized(p+(0..4096*pages-1));")
  IO.println ("    behavior accept:\n      assumes " ++ ok ++ ";")
  IO.println "      assigns p[0..4096*pages-1];"
  IO.println "      ensures \\result == pages;"
  IO.println "      ensures \\forall integer j; 0 <= j < pages ==> p[j*4096] == tag;"
  IO.println "      ensures \\forall integer j, k; 0 <= j < pages && 0 < k < 4096 ==> p[j*4096+k] == \\old(p[j*4096+k]);"
  IO.println ("    behavior refuse:\n      assumes !" ++ ok ++ ";")
  IO.println "      assigns \\nothing;\n      ensures \\result == 0;\n    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [n,t] := (line.splitOn " ").mapM String.toNat?
      | throw (IO.userError "invalid touch event")
    if n > 3 && allowed n t then throw (IO.userError "outside fixture")
    let (r,s) := run initial n t
    IO.println s!"{r} {s 0} {s 4096} {s 8192}"
