import Capacity
open Capacity

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected capacity events")
  let lines ← IO.FS.lines path
  if lines.size ≠ script.length then throw (IO.userError "wrong event count")
  let mut s := initial
  for line in lines, command in script.map Point.a do
    let some [op,owner,epoch,x] := (line.splitOn " ").mapM String.toNat?
      | throw (IO.userError "invalid event")
    let a : Command := ⟨op,owner,epoch,x⟩
    if a ≠ command then throw (IO.userError "unexpected event")
    let t := step s a
    if !balanced t.pool then throw (IO.userError "unbalanced pool")
    if t.reason ≠ 0 ∧ t.pool ≠ s then throw (IO.userError "refusal changed pool")
    IO.println (String.intercalate " " ((report t).map toString))
    s := t.pool
  if s ≠ {initial with epoch := 3} then throw (IO.userError "unsettled pool")
