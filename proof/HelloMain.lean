import Hello
open Hello

def terms := ["0 < v.kind","v.kind <= 2","0 < v.lane","v.lane <= 2",
  "0 < v.here","v.here <= 2","0 < v.peer","v.peer <= 2","v.here != v.peer",
  "v.job != 0","v.attempt != 0","v.boot != 0","v.remote != 0","v.binding != 0","v.policy != 0",
  "v.version == 1","v.features == 7","v.rx_kind == v.kind","v.rx_lane == v.lane",
  "v.sender == v.peer","v.receiver == v.here","v.rx_job == v.job","v.rx_attempt == v.attempt",
  "v.sender_boot == v.remote","v.receiver_boot == v.boot",
  "v.rx_binding == v.binding","v.rx_policy == v.policy"]

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected hello events")
  IO.println "ACSL-BEGIN"
  IO.println "/*@ assigns \\nothing;"
  let guard := "(" ++ String.intercalate " && " terms ++ ")"
  for (label,g,n) in [("allow",guard,1),("deny","!" ++ guard,0)] do
    IO.println s!"    behavior {label}:\n      assumes {g};\n      ensures \\result == {n};"
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [a,b,c,d,e,f,g,h,i,j,k,l,m,n,o,p,q,r,s,t,u,w] :=
        (line.splitOn " ").mapM String.toNat? | throw (IO.userError "invalid hello event")
    let view : View := ⟨⟨a,b,c,d,e,f,g,h,i,j⟩,⟨k,l,m,n,o,p,q,r,s,t,u,w⟩⟩
    IO.println (if allow view then 1 else 0)
