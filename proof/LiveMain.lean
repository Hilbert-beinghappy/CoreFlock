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
  for total in [8192,65536,262144,2097152] do
    for pos in [0,total-1,total] do
      IO.println (ObjectTrial.row total pos)
  for m in [1,2,3] do
    for s in [1,2] do
      IO.println (if Sustained.schedule m s then 1 else 0)
  for r in [0,1,2] do
    for s in [1,2] do
      for i in [0,31] do
        IO.println (Sustained.operation r s i)
  for b in [false,true] do
    for n in [0,9999,10000,29999,30000] do
      IO.println (Deadline.remaining 0 n (StreamWindow.budget b))
  for p in List.range 8 do
    IO.println (SwapTrial.advance p (p+1) 96 96 1 1)
  for p in [0,1,2,95,96] do
    IO.println (SwapTrial.slot p)
  for s in [1,2] do
    IO.println (SwapTrial.operation 96 s)
  for n in [0,1,5001,30000,30001] do
    for r in [0,1] do
      IO.println (Pressure.renewal 1 n 13 13 1 1 r)
  for i in [24,25] do
    IO.println (Pressure.renewal 1 5001 i i 1 1 0)
  for i in [0,1,2,96,97] do
    for e in [2,3,4,5] do
      IO.println (Supervisor.ticket i e)
