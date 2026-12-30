import Use
open Use

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected use snapshots file")
  let mut count := 0
  for line in (← IO.FS.lines path) do
    let some words := (line.splitOn " ").mapM String.toNat?
      | throw (IO.userError "invalid use snapshot")
    let [phase, g, q, used, i, owner, rev, now, j, who, gen, ver, size, due, grant, holder] := words
      | throw (IO.userError "expected 16 fields")
    if words.any (· > Ledger.limit) then throw (IO.userError "out of range")
    let s : Ledger.Slot := ⟨phase, g, q, used⟩
    let c : Scope := ⟨i, owner, rev, now⟩
    let e : Evidence := ⟨j, who, gen, ver, size, due, grant, holder⟩
    let valid : Bool := decide (phase ≤ 6 ∧ used ≤ 4 ∧ (phase = 0 ↔ used = 0) ∧
      (phase ≠ 0 → g > 0))
    if !valid then throw (IO.userError "invalid slot state")
    let t := result s c e
    let row := [verdict s c e, t.phase, t.gen, t.seq, t.used, offset s c e,
      excess s c e, excess t c e] ++ Ledger.account t.phase
    IO.println (String.intercalate " " (row.map toString))
    count := count + 1
  if count = 0 then throw (IO.userError "empty use snapshots")
