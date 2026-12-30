import Live
def main : IO Unit := do
  for h in [false,true] do
    for x in [false,true] do
      for g in [false,true] do
        IO.println (Live.bind h x g)
  for n in [0,1,2,2999,3000,3001,3002] do
    IO.println (Deadline.remaining 1 n 3000)
  for n in Meter.exampleRun.2.2 do
    IO.println n
  for n in [1,2,3,199,200] do
    IO.println ((Adjacent.group n).length * 16)
