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
  let mut state : FormalMeter.State := ⟨0,0,0⟩
  for (e,l,r) in [(7200001,0,0),(7200001,0,0),(7200001,1,0),(7200002,1,0),
                  (7200002,0,1),(7200003,1,0)] do
    let (next,code) := FormalMeter.step state 1 18000000 e 30000 r l 1024
    IO.println s!"{code} {next.last} {next.ctrl} {next.data}"
    state := next
  for mode in List.range 9 do
    IO.println s!"{SwapCalibration.workload mode} {SwapCalibration.alarmSeconds mode}"
  for sample in [[1,2,1],[2,2,2],[1,0,1],[1,1,1]] do
    IO.println (sample.foldl CalibrationPath.observe 0)
  for (p,o,b,m) in [(1,514,0,1),(2,514,0,1),(2,514,1048576,1),(2,513,2097152,1),
                     (2,514,2097152,0),(2,514,2097152,1),(3,514,2097152,1),(0,514,2097152,1)] do
    IO.println (Withhold.step p o b m)
  for h in [0,1,2] do
    for m in [0,1,2] do
      IO.println (SlotCheck.action h m)
  for p in [0,1,511,512,4294967295] do
    IO.println (PageFault.range p)
  for op in [513,514,515,516,517] do
    IO.println (OldVersion.version op)
  for (n,h,a,b) in [(2097152,1,1,0),(2097152,1,0,1),(2097152,1,1,1),
                     (2097152,0,1,0),(2097151,1,1,0),(2097152,1,0,0)] do
    IO.println (if OldContent.reject 516 n h a b then 1 else 0)
  for (s,p,w,e) in [(0,1048576,1051648,1),(1,1048575,1051647,1),(0,1048576,1051648,0),
                     (0,1048575,1051647,1),(1,1048575,1051648,1),(2,0,3072,1)] do
    IO.println (if Interrupted.observed s p w e then 1 else 0)
  for (p,d,e,a,b) in [(2,0,1,0,0),(4,0,1,2103296,2103296),(4,1,1,2103296,2103296),
                      (4,0,0,2103296,2103296),(4,0,1,2103296,2103295),(3,0,1,0,0)] do
    IO.println (BeforeDecision.classify p d e a b)
  for events in [[1,4,2,3],[1,2,3,3]] do
    for phase in LostReply.trace 1 events do
      IO.println phase
  for (a,b,e) in [(1,2,1),(3,3,1),(1,2,0),(3,3,0),(2,3,1),(3,4,1)] do
    IO.println (DecisionEOF.retained a b e)
  for i in [0,1,384,385,768,769,1152,1153] do
    for e in [2,3,4,5] do
      IO.println (FullSequence.ticket i e)
  for op in [0,1,384,385,768,769,1152,1153] do
    for sender in [1,2] do
      IO.println (PoolFrame.wire op sender)
  for (c,o,v) in [(1,17,1),(2,384,1),(3,388,1),(4,615,1),(5,769,1),(5,388,1),(5,769,0),(0,17,1)] do
    IO.println (SparseCycle.step c o v)
  for r in [1,2,3] do
    for i in [0,1,2,3] do
      IO.println (LockedCycle.slot r i)
  for i in [0,7,31,32,63,64,95,383,384] do
    IO.println (MatchedRoute.fill i)
    IO.println (MatchedRoute.swap i)
  for (n,c,o,v) in [(8,1,2,1),(8,8,37,1),(8,9,385,1),(8,16,392,1),(96,96,93,1),
                    (96,97,385,1),(96,192,480,1),(96,192,480,0),(96,192,479,1),(96,0,2,1)] do
    IO.println (LockedCalibration.step n c o v)
  let mut spaced : Pace.State := ⟨0,0⟩
  for (tick,lane) in [(0,1),(1,1),(1,0),(3,1),(4,1),(7199999,1),(7200000,1),(0,1)] do
    let p := SpacedData.step spaced ⟨tick,lane,48,0⟩
    IO.println s!"{p.1} {p.2.ctrl} {p.2.data}"
    spaced := p.2
  for (b,v) in [(0,1),(0,2),(383,2),(384,1),(767,2),(768,1),(0,0),(1,3)] do
    IO.println (BinaryManifest.offset b v)
