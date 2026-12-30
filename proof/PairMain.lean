import Pair
open Pair

def matchLane (field : String) (lane : Nat) : List String :=
  let l := "s->" ++ field ++ "."
  let names := ["here","peer","job","attempt","boot","remote","generation"]
  (names.map fun f => l ++ "key." ++ f ++ " == s->key." ++ f) ++
    [l ++ "lane == " ++ toString lane,l ++ "ref != 0",l ++ "flags == 31"]

def terms := ["((s->key.here == 1 && s->key.peer == 2) || (s->key.here == 2 && s->key.peer == 1))",
              "s->key.job != 0","s->key.attempt != 0","s->key.boot != 0","s->key.remote != 0",
              "s->key.generation != 0","s->stop == 0","s->tick < s->expiry","s->expiry <= 7200000"] ++
              matchLane "ctrl" 1 ++ matchLane "data" 2 ++ ["s->ctrl.ref != s->data.ref"]

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected pair events")
  IO.println "ACSL-BEGIN"
  IO.println "/*@ requires \\valid_read(s);\n    requires \\initialized(s);\n    assigns \\nothing;"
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
