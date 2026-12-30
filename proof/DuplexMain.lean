import Duplex
open Duplex
def main : IO Unit := do
  for n in List.range 202 do
    for s in [1,2] do
      IO.println (if examplePair 6 n s then 1 else 0)
