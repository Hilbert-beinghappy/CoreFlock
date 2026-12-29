import Bytes
open Bytes

def fields (c : Cell) : List Nat :=
  [c.slot.phase, c.slot.gen, c.slot.seq, c.slot.used, c.payload.b0, c.payload.b1,
   c.payload.b2, c.payload.b3, if c.wiped then 1 else 0]

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected byte events file")
  let mut b := initial
  let mut count := 0
  for line in (← IO.FS.lines path) do
    let some [i, op, k, g, n, x, v] := (line.splitOn " ").mapM String.toNat?
      | throw (IO.userError "invalid byte event")
    if [i,op,k,g,n,x,v].any (· > Ledger.limit) then throw (IO.userError "out of range")
    let (t, ok, value) := applyAt b i op ⟨k,g,n,x,v⟩
    let row := [ok,value] ++ fields t.left ++ fields t.right
    IO.println (String.intercalate " " (row.map toString))
    b := t
    count := count + 1
  if count = 0 then throw (IO.userError "empty byte trace")
