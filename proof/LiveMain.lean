import Live
def main : IO Unit := do
  for h in [false,true] do
    for x in [false,true] do
      for g in [false,true] do
        IO.println (Live.bind h x g)
