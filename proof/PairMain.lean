import Pair
open Pair

def matchLane (field : String) (lane : Nat) : List String :=
  let l := "v." ++ field ++ "_"
  let names := ["here","peer","job","attempt","boot","remote","generation"]
  (names.map fun f => l ++ f ++ " == v." ++ f) ++
    [l ++ "lane == " ++ toString lane,l ++ "ref != 0",l ++ "flags == 31"]

def terms := ["0 < v.here","v.here <= 2","0 < v.peer","v.peer <= 2","v.here != v.peer",
              "v.job != 0","v.attempt != 0","v.boot != 0","v.remote != 0",
              "v.generation != 0","v.stop == 0","v.tick < v.expiry","v.expiry <= 7200000"] ++
              matchLane "ctrl" 1 ++ matchLane "data" 2 ++ ["v.ctrl_ref != v.data_ref"]

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected pair events")
  IO.println "ACSL-BEGIN"
  IO.println "/*@ assigns \\nothing;"
  let guard := "(" ++ String.intercalate " && " terms ++ ")"
  for (label,g,n) in [("allow",guard,1),("deny","!" ++ guard,0)] do
    IO.println s!"    behavior {label}:\n      assumes {g};\n      ensures \\result == {n};"
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [a,b,d,e,f,g,h,t,x,s,i,j,k,l,m,n,o,p,q,r,u,v,w,y,z,aa,bb,cc,dd,ee] :=
        (line.splitOn " ").mapM String.toNat? | throw (IO.userError "invalid pair event")
    let view : View := ⟨⟨a,b,d,e,f,g,h⟩,t,x,s,⟨⟨i,j,k,l,m,n,o⟩,p,q,r⟩,
      ⟨⟨u,v,w,y,z,aa,bb⟩,cc,dd,ee⟩⟩
    IO.println (if allow view then 1 else 0)
