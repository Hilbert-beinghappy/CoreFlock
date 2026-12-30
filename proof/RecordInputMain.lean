import RecordInput
open Session RecordInput

def main : IO Unit := do
  let m := send (localA 6) 1 1
  for n in List.range 50 do
    IO.println (if accepts (localB 6) 1 1 n true m then 1 else 0)
  for ok in [accepts (localB 6) 1 1 48 false m,
      accepts (localB 6) 1 2 48 true m,accepts (localB 7) 1 1 48 true m,
      accepts (localA 6) 2 2 48 true (send (localB 6) 2 2)] do
    IO.println (if ok then 1 else 0)
