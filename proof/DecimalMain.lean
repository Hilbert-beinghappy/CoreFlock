import Decimal
open Decimal

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected decimal events")
  let guardText := "((d.state == 0 && d.value == 0) || (d.state == 1 && d.value > 0)) && c >= 48 && c <= 57 && 10 * d.value + (c - 48) <= 18446744073709551615"
  IO.println "ACSL-BEGIN"
  IO.println "/*@ assigns \\nothing;"
  for (label,cond,n,s) in [("accept",guardText,"10 * d.value + (c - 48)","1"),("reject","!(" ++ guardText ++ ")","0","2")] do
    IO.println s!"    behavior {label}:\n      assumes {cond};\n      ensures \\result.value == {n} && \\result.state == {s};"
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [v,s,c] := (line.splitOn " ").mapM String.toNat? | throw (IO.userError "invalid event")
    let d := feed v s c
    IO.println s!"{d.1} {d.2}"
