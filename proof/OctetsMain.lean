import Octets
open Octets

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected octet events")
  IO.println "ACSL-BEGIN"
  IO.println "/*@ assigns \\nothing;"
  for (field,term) in [("a","n / 16777216"),("b","(n / 65536) % 256"),
                       ("c","(n / 256) % 256"),("d","n % 256")] do
    IO.println s!"    ensures \\result.{field} == {term};"
  IO.println "*/"
  IO.println "/*@ assigns \\nothing;"
  IO.println "    ensures \\result == v.a * 16777216 + v.b * 65536 + v.c * 256 + v.d;"
  IO.println "*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [n,a,b,c,d] := (line.splitOn " ").mapM String.toNat? |
      throw (IO.userError "invalid octet event")
    let v := encode n
    let word := decode ⟨a,b,c,d⟩
    IO.println s!"{v.a} {v.b} {v.c} {v.d} {word}"
