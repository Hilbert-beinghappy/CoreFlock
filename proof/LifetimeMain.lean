import Lifetime
open Lifetime

def fields (c : Bytes.Cell) : List Nat :=
  [c.slot.phase, c.slot.gen, c.slot.seq, c.slot.used,
   c.payload.b0, c.payload.b1, c.payload.b2, c.payload.b3, if c.wiped then 1 else 0]

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected lifetime events")
  let lines ← IO.FS.lines path
  if lines.size ≠ script.length then throw (IO.userError "wrong event count")
  let mut b := Bytes.initial
  let mut t := 1
  for line in lines, command in script.map Point.a do
    let some [i,o,k,g,q,x,v,p,r] := (line.splitOn " ").mapM String.toNat?
      | throw (IO.userError "invalid event")
    let a : Input := ⟨i,o,k,g,q,x,v,p,r⟩
    if a ≠ command then throw (IO.userError "unexpected event")
    let (next, code, readback) := step b t a
    let row := [code,readback] ++ fields next.left ++ fields next.right ++ count next
    IO.println (String.intercalate " " (row.map toString))
    b := next
    t := t + 1
  if b ≠ finalPool then throw (IO.userError "unsettled pool")
