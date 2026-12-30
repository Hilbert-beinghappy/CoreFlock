import UseBridge

open Use

def Use.Word.acsl : Word → String
  | .phase => "s.phase"
  | .gen => "s.gen"
  | .used => "s.used"
  | .slot => "slot"
  | .owner => "owner"
  | .revision => "revision"
  | .now => "now"
  | .target => "e.slot"
  | .subject => "e.owner"
  | .generation => "e.gen"
  | .version => "e.revision"
  | .size => "e.used"
  | .deadline => "e.until"
  | .grant => "e.grant"
  | .holder => "e.holder"
  | .num n => toString n

def Use.Check.acsl : Check → String
  | .eq a b => "(" ++ a.acsl ++ " == " ++ b.acsl ++ ")"
  | .lt a b => "(" ++ a.acsl ++ " < " ++ b.acsl ++ ")"
  | .le a b => "(" ++ a.acsl ++ " <= " ++ b.acsl ++ ")"
  | .both a b => "(" ++ a.acsl ++ " && " ++ b.acsl ++ ")"
  | .either a b => "(" ++ a.acsl ++ " || " ++ b.acsl ++ ")"
  | .neg a => "!" ++ a.acsl

def render : Clause → String
  | .status => r"\result == 0 || \result == 1 || \result == 6 || \result == 7"
  | .branch code condition =>
    r"(\result == " ++ toString code ++ ") <==>\n        " ++ condition.acsl

def main : IO Unit := do
  IO.println r"/*@ assigns \nothing;"
  for clause in clauses do
    IO.println ("    ensures " ++ render clause ++ ";")
  IO.println "*/"
