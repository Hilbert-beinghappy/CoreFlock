import Admission
open Admission
def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected admission events")
  let guardText := String.intercalate " && " [
    "(v.actor == 1 || v.actor == 2)", "v.session != 0", "v.claimed == v.session",
    "v.now < v.expiry", "v.policy != 0", "v.revision == v.policy", "v.approved != 0",
    "v.image == v.approved", "v.changes == 0", "v.origin != 0", "v.target != 0",
    "v.input <= 1", "v.ancestors <= 1", "v.output <= 1",
    "(v.origin == v.target || (v.input == 1 && v.ancestors == 1))",
    "v.output <= v.input", "v.output <= v.ancestors", "v.bytes > 0",
    "v.used + v.bytes <= v.ceiling", "v.live == 1", "v.authorized == 1"]
  IO.println "ACSL-BEGIN"
  IO.println "/*@ assigns \\nothing;"
  for (label,cond,n) in [("allow",guardText,"1"),("deny","!(" ++ guardText ++ ")","0")] do
    IO.println s!"    behavior {label}:\n      assumes {cond};\n      ensures \\result == {n};"
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [a,b,c,d,e,f,g,h,i,j,k,l,m,n,o,p,q,r,s,t] :=
      (line.splitOn " ").mapM String.toNat? | throw (IO.userError "invalid event")
    IO.println (check ⟨a,b,c,d,e,f,g,h,i,j,k,l,m,n,o,p,q,r,s,t⟩)
