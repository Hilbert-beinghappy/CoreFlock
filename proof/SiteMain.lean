import Site
open Site

def guards (r : String) : List String :=
  let fields := ["host","root","engine","worker","epoch"]
  fields.map (fun f => r ++ "." ++ f ++ " != 0") ++
  fields.map (fun f => r ++ ".seen_" ++ f ++ " == " ++ r ++ "." ++ f) ++
  [r ++ ".live == 1",r ++ ".trusted == 1"]

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected site events")
  let g := String.intercalate " && " (guards "a" ++ guards "b" ++
    ["host","root","engine","worker"].map (fun f => "a." ++ f ++ " != b." ++ f))
  IO.println "ACSL-BEGIN"
  IO.println "/*@ assigns \\nothing;"
  for (label,cond,n) in [("allow",g,"1"),("deny","!(" ++ g ++ ")","0")] do
    IO.println s!"    behavior {label}:\n      assumes {cond};\n      ensures \\result == {n};"
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [a,b,c,d,e,f,g1,h,i,j,k,l,m,n,o,p,q,r,s,t,u,v,w,x] :=
      (line.splitOn " ").mapM String.toNat? | throw (IO.userError "invalid event")
    IO.println (check ⟨a,b,c,d,e,f,g1,h,i,j,k,l⟩ ⟨m,n,o,p,q,r,s,t,u,v,w,x⟩)
