import Views
open Views

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected event file")
  let mut s := fresh 0 1
  for line in ← IO.FS.lines path do
    let some [op,i,o,l,a,g,v,d] := (line.splitOn " ").mapM String.toNat?
      | throw (IO.userError "invalid event")
    let r := step s ⟨op,i,o,l,a,g,v,d⟩
    if r.reason != 0 && (r.s != s || r.read != 0 || r.k != 0) then throw (IO.userError "refusal")
    let slots := r.s.blocks.map (·.slot) ++ [r.s.left,r.s.right]
    if slots.mergeSort != [0,1,2,3,4,5] then throw (IO.userError "slot alias")
    for b in r.s.blocks, j in List.range 4 do
      if held b && writing r.s.w j then throw (IO.userError "conflict")
    IO.println (String.intercalate " " ((report r).map toString))
    s := r.s
