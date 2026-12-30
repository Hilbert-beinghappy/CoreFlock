import Progress
open Progress
def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected progress events")
  let guardText := "(n == 384 || n == 1536) && a != 0 && c > 0 && c <= 4*n && e.attempt == a && e.seq == c && e.verified == 1 && e.final_version == 2"
  let checks := [
    ("firstLocal","c <= n","c-1",1,"4294967295",0),
    ("firstRemote","n < c && c <= 2*n","n + (5*(c-n-1) + 1)%n",1,"c-n-1",2),
    ("secondLocal","2*n < c && c <= 3*n","4*n-c",2,"4294967295",0),
    ("secondRemote","3*n < c","(7*(c-3*n-1) + 3)%n",2,"5*n-c",2)]
  IO.println "ACSL-BEGIN"
  IO.println "/*@ assigns \\nothing;"
  IO.println s!"    behavior reject:\n      assumes !({guardText});\n      ensures \\result == 0;"
  for (label,range,id,v,x,o) in checks do
    IO.println s!"    behavior {label}:\n      assumes {guardText} && {range};"
    IO.println s!"      ensures \\result == ((e.id == {id} && e.input == {v} && e.evict == {x} && e.outbound == {o}) ? c+1 : 0);"
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [n,a,c,b,s,i,v,f,x,o,h] := (line.splitOn " ").mapM String.toNat? |
      throw (IO.userError "invalid event")
    IO.println (step n a c ⟨b,s,i,v,f,x,o,h⟩)
