import Range
open Range

def scalar (r : Option Nat) : List Nat :=
  [if r.isSome then 1 else 0, commit 41 r, 42, 43, 44, 45, 46]

def evalRow (k x y z w : Nat) : Option (List Nat) := do
  match k with
  | 0 => return scalar (checkedAdd x y)
  | 1 => return scalar (checkedMul x y)
  | 2 => return scalar (alignUp x y)
  | 3 =>
    let r := carve ⟨x,y⟩ z w
    let p := commit ⟨⟨41,42⟩,⟨43,44⟩,⟨45,46⟩⟩ r
    return [if r.isSome then 1 else 0, p.left.lo,p.left.hi,p.body.lo,p.body.hi,p.right.lo,p.right.hi]
  | 4 =>
    let r := merge ⟨x,y⟩ ⟨z,w⟩
    let p := commit ⟨41,42⟩ r
    return [if r.isSome then 1 else 0,p.lo,p.hi,43,44,45,46]
  | _ => none

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected file")
  for line in (← IO.FS.lines path) do
    let some [k,x,y,z,w] := (line.splitOn " ").mapM String.toNat?
      | throw (IO.userError "invalid row")
    if [k,x,y,z,w].any (· > max64) then throw (IO.userError "out of range")
    let some result := evalRow k x y z w | throw (IO.userError "invalid action")
    IO.println (String.intercalate " " (result.map toString))
