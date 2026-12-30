import Resident
def main : IO Unit := do
  for n in Resident.trace 1 1 [1,2,3,4,5,2,3,4,5] do
    IO.println n
