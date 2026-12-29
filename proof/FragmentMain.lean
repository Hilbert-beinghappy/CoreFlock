import Fragment
open Fragment

def inputs (w : Nat) (xs : List (Command × Nat)) : List (List Nat) :=
  xs.map fun item => [w, item.1.op, item.1.x, item.1.y]

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected fragmentation file")
  let lines ← IO.FS.lines path
  let commands := inputs full largeScript ++ inputs small smallScript
  if lines.size ≠ commands.length then throw (IO.userError "wrong event count")
  let mut m := 0
  for line in lines, command in commands do
    let some [w,op,x,y] := (line.splitOn " ").mapM String.toNat?
      | throw (IO.userError "invalid event")
    if [w,op,x,y] != command then throw (IO.userError "unexpected event")
    if op = 0 ∧ m ≠ 0 then throw (IO.userError "uncleared pool")
    let a : Command := ⟨op,x,y⟩
    let t := step w m a
    if !balanced w t.mask then throw (IO.userError "unbalanced pool")
    if t.reason ≠ 0 ∧ t.mask ≠ m then throw (IO.userError "refusal changed mask")
    IO.println (String.intercalate " " ((report w a t).map toString))
    m := t.mask
  if m ≠ 0 then throw (IO.userError "retained allocations")
