import Lease
open Lease

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected lease event file")
  let mut s := initial
  let mut count := 0
  for line in (← IO.FS.lines path) do
    let some [kind, boot, gen, evidence] := (line.splitOn " ").mapM String.toNat?
      | throw (IO.userError "malformed lease event")
    if [kind, boot, gen, evidence].any (· > Ledger.limit) then
      throw (IO.userError "out of range")
    let t := step s ⟨kind, boot, gen, evidence⟩
    let row := [if t = s then 0 else 1, t.mode, t.boot, t.slot.phase, t.slot.gen,
                t.slot.seq, t.slot.used, writer t.mode, original t.mode] ++ Ledger.account t.slot.phase
    IO.println (String.intercalate " " (row.map toString))
    count := count + 1
    s := t
  if count = 0 then throw (IO.userError "empty lease trace")
