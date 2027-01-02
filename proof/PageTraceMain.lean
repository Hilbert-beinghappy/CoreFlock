import Live
open PageTrace

def main : IO Unit := do
  for t in [:8] do
    for n in [:1280] do
      let w := if t = 4 ∨ (t = 5 ∧ n%10 < 3) ∨ t = 7 then 1 else 0
      IO.println s!"{t} {n} {address t n} {width t} {w}"
