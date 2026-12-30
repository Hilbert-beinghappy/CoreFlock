import Guest
open Guest

def main : IO Unit := do
  for (f,c) in [(0,0),(5,0),(0,4),(4,0),(5,0),(5,0),(5,0),(8,0),(8,0),(0,0)] do
    let p := if f = 8 then 0 else path f c
    let v := if f = 0 && c = 0 then Mapping.verdict (Mapping.sample 0 16777216) else 0
    IO.println s!"16777216 {p} {f} {if c = 0 then 0 else 1} {v}"
  for need in [805306369,1610612736] do
    let f := if Single.fits 805306368 16777216 need then 0 else 8
    IO.println s!"{need} 0 {f} 0 0"
  for _ in [:2] do
    let v := Mapping.verdict (Mapping.sample 1 Preflight.pinned)
    IO.println s!"{Preflight.pinned} {path 0 0} 0 0 {v}"
  for (p,c,o,n) in [(11,12,11,822083584),(11,12,12,822083583),(11,12,12,822083584)] do
    IO.println s!"{p} {c} {o} {n} {FreshTenant.accept p c o n}"
