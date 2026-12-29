import Bridge
open Ledger

def fields (s : Slot) := [s.phase, s.gen, s.seq, s.used]

def main (args : List String) : IO Unit := do
  if args = ["--acsl"] then return ← IO.println acslRules
  let [path] := args | throw (IO.userError "expected events file")
  let mut b := initial
  let mut count := 0
  for line in (← IO.FS.lines path) do
    let some [i, k, g, n, u] := (line.splitOn " ").mapM String.toNat?
      | throw (IO.userError "malformed event")
    if [i,k,g,n,u].any (· > limit) then throw (IO.userError "out of range")
    let t := applyAt b i ⟨k, g, n, u⟩
    let row := [if t = b then 0 else 1] ++ fields t.left ++ fields t.right ++ totals t
    IO.println (String.intercalate " " (row.map toString))
    count := count + 1
    b := t
  if count = 0 then throw (IO.userError "empty trace")
