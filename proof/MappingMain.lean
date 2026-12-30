import Mapping
open Mapping

def name : Field → String
  | .mode => "mode" | .pid => "pid" | .epoch => "epoch" | .base => "base"
  | .need => "need" | .owner => "owner" | .observed => "observed"
  | .lo => "lo" | .hi => "hi" | .count => "count" | .page => "page"
  | .size => "size" | .rss => "rss" | .anon => "anon" | .locked => "locked"
  | .swap => "swap" | .file => "file" | .shared => "shared" | .ksm => "ksm" | .flags => "flags"

def emit : Test → String
  | .eq a b => s!"s->{name a} == s->{name b}"
  | .constEq a n => s!"s->{name a} == {n}"
  | .positive a => s!"s->{name a} > 0"
  | .aligned => "s->base % 4096 == 0"
  | .span => "s->lo < s->hi && s->hi - s->lo == s->need"

def guardText (xs : List Test) := "(" ++ String.intercalate " && " (xs.map emit) ++ ")"

def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "expected mapping events")
  IO.println "ACSL-BEGIN"
  IO.println "/*@ requires \\valid_read(s);\n    requires \\initialized(s);\n    assigns \\nothing;"
  for (label, guard, result) in [("probe",guardText small,1),("pool",guardText full,2),
      ("deny","!" ++ guardText small ++ " && !" ++ guardText full,0)] do
    IO.println s!"    behavior {label}:\n      assumes {guard};\n      ensures \\result == {result};"
  IO.println "    complete behaviors;\n    disjoint behaviors;\n*/"
  IO.println "ACSL-END"
  for line in ← IO.FS.lines path do
    let some [m,p,e,b,n,o,g,l,h,c,q,z,r,a,k,w,f,d,x,t] := (line.splitOn " ").mapM String.toNat?
      | throw (IO.userError "invalid mapping event")
    let s : Sample := fun
      | .mode => m | .pid => p | .epoch => e | .base => b | .need => n
      | .owner => o | .observed => g | .lo => l | .hi => h | .count => c
      | .page => q | .size => z | .rss => r | .anon => a | .locked => k
      | .swap => w | .file => f | .shared => d | .ksm => x | .flags => t
    IO.println (verdict s)
