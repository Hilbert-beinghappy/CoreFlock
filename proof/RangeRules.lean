import RangeBridge

open Range

structure Columns where
  guard : String
  outputs : List (String × String)

def rules : List Columns := [
  ⟨"y <= cf_max - x", [("*out", "x + y")]⟩,
  ⟨"(y == 0 || x <= cf_max / y)", [("*out", "x * y")]⟩,
  ⟨"(a > 0 && cf_padding(x,a) <= cf_max - x)", [("*out", "cf_start(x,a)")]⟩,
  ⟨"(s.lo <= s.hi && n > 0 && a > 0 && cf_start(s.lo,a) + n <= s.hi)",
   [("out->left.lo", "s.lo"), ("out->left.hi", "cf_start(s.lo,a)"),
    ("out->body.lo", "cf_start(s.lo,a)"), ("out->body.hi", "cf_start(s.lo,a) + n"),
    ("out->right.lo", "cf_start(s.lo,a) + n"), ("out->right.hi", "s.hi")]⟩,
  ⟨"(l.lo <= l.hi && r.lo <= r.hi && l.hi == r.lo)", [("out->lo", "l.lo"), ("out->hi", "r.hi")]⟩]

def frame (cols : Columns) (old : Bool) : String :=
  let equalities := cols.outputs.map fun (field, value) =>
    field ++ " == " ++ (if old then r"\old(" ++ field ++ ")" else value)
  if equalities.length = 1 then String.join equalities
  else "(" ++ String.intercalate " &&\n        " equalities ++ ")"

def render (cols : Columns) : Clause → String
  | .status => r"\result == 0 || \result == 1"
  | .decision => r"(\result == 1) <==> " ++ cols.guard
  | .refusal => r"\result == 0 ==> " ++ frame cols true
  | .success => r"\result == 1 ==> " ++ frame cols false

def main : IO Unit := do
  IO.println ("/*@ logic integer cf_max = " ++ toString max64 ++ ";")
  IO.println "    logic integer cf_padding(integer x, integer a) ="
  IO.println "        a == 0 ? 0 : (x % a == 0 ? 0 : a - x % a);"
  IO.println "    logic integer cf_start(integer x, integer a) = x + cf_padding(x,a);"
  IO.println "*/"
  for cols in rules do
    IO.println r"/*@ requires \valid(out);"
    IO.println "    assigns *out;"
    for clause in clauses do
      IO.println ("    ensures " ++ render cols clause ++ ";")
    IO.println "*/"
