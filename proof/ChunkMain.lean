import Chunk
open Chunk

def terms :=
  let ids := ["binding","job","attempt","policy","operation","object","version","slot"]
  (ids.map fun s => "v." ++ s ++ " != 0") ++ ["v.live == 1"] ++
  ((ids ++ ["block","total"]).map fun s => "v.rx_" ++ s ++ " == v." ++ s) ++
  ["v.offset == v.cursor","v.total <= 2097152","v.cursor < v.total",
   "v.count != 0","v.count <= 16384","v.count <= v.total - v.cursor"]

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected chunk events")
  IO.println "ACSL-BEGIN"
  IO.println "/*@ assigns \\nothing;"
  let cond := "(" ++ String.intercalate " && " terms ++ ")"
  for (label,g,n) in [("allow",cond,"v.cursor + v.count"),("deny","!" ++ cond,"0")] do
    IO.println s!"    behavior {label}:\n      assumes {g};\n      ensures \\result == {n};"
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [a,b,c,d,e,f,g,h,i,j,k,l,m,n,o,p,q,r,s,t,u,w,x,y] :=
        (line.splitOn " ").mapM String.toNat? | throw (IO.userError "invalid chunk")
    IO.println (propose ⟨⟨a,b,c,d,e,f,g,h,i,j⟩,k,l,⟨m,n,o,p,q,r,s,t,u,w⟩,x,y⟩)
