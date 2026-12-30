import Swap
open Swap

def probe (s : Pool) : IO Unit := do
  for op in List.range 17 do
    for fault in List.range 4 do
      let b := if fault = 1 then 0 else s.boot
      let i := s.txn + (if op = 1 then 1 else 0) + (if fault = 2 then 1 else 0)
      let e := if fault = 3 then 0 else 1
      let (r,t) := step s op b i e
      if authority t != (X,Y) || (r != 1 && t != s) || (fault != 0 && r != 0) then
        throw (IO.userError "invalid transition")
      IO.println (String.intercalate " " ((report r t).map toString))

def main (args : List String) : IO Unit := do
  let [path,mode] := args | throw (IO.userError "expected events")
  let mut s : Pool := {}
  for line in ← IO.FS.lines path do
    let some [op,b,i,e] := (line.splitOn " ").mapM String.toNat?
      | throw (IO.userError "invalid event")
    if mode = "probe" then probe s
    let (r,t) := step s op b i e
    if authority t != (X,Y) then throw (IO.userError "lost authority")
    if mode = "trace" then IO.println (String.intercalate " " ((report r t).map toString))
    s := t
