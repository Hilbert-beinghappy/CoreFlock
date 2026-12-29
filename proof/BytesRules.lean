import BytesBridge

open Bytes

def Bytes.Word.acsl : Word → String
  | .phase => "phase"
  | .gen => "g"
  | .seq => "n"
  | .used => "used"
  | .kind => "k"
  | .incoming => "gen"
  | .ticket => "seq"
  | .index => "index"
  | .value => "value"
  | .num n => toString n

def Bytes.Check.acsl : Check → String
  | .eq a b => "(" ++ a.acsl ++ " == " ++ b.acsl ++ ")"
  | .lt a b => "(" ++ a.acsl ++ " < " ++ b.acsl ++ ")"
  | .le a b => "(" ++ a.acsl ++ " <= " ++ b.acsl ++ ")"
  | .both a b => "(" ++ a.acsl ++ " && " ++ b.acsl ++ ")"
  | .either a b => "(" ++ a.acsl ++ " || " ++ b.acsl ++ ")"

def logicRules : String :=
  String.intercalate "\n" [
    "/*@ predicate cf_bytes_allow(integer phase, integer g, integer n, integer used,",
    "                             integer k, integer gen, integer seq, integer index, integer value) =",
    "        " ++ allowed.acsl ++ ";",
    "    logic integer cf_bytes_out(integer ok, integer k, integer index, integer value,",
    "                               integer i, integer prior) =",
    "        ok == 1 && k == 2 ? 0 : (ok == 1 && k == 1 && index == i ? value : prior);",
    "    logic integer cf_bytes_get(integer index, integer b0, integer b1, integer b2, integer b3) =",
    "        index == 0 ? b0 : (index == 1 ? b1 : (index == 2 ? b2 : b3));",
    "*/"]

def accepted := "cf_bytes_allow(s.phase,s.gen,s.seq,s.used,k,gen,seq,index,value)"

def fieldName (i : Fin 4) := "p->b" ++ toString i.val

def render : Clause → String
  | .status => r"\result == 0 || \result == 1"
  | .decision => r"(\result == 1) <==> " ++ accepted
  | .field i =>
    fieldName i ++ r" == cf_bytes_out(\result,k,index,value," ++ toString i.val ++
    r",\old(" ++ fieldName i ++ "))"
  | .readback =>
    r"*readback == (\result == 1 && k == 0 ?" ++ "\n" ++
    r"        cf_bytes_get(index,\old(p->b0),\old(p->b1),\old(p->b2),\old(p->b3)) : \old(*readback))"

def frame : Behavior → String × String × String
  | .deny => ("denied", "!" ++ accepted, r"\nothing")
  | .fetch => ("fetch", accepted ++ " && k == 0", "*readback")
  | .store i =>
    ("store_b" ++ toString i.val, accepted ++ " && k == 1 && index == " ++ toString i.val,
     fieldName i)
  | .erase => ("erase", accepted ++ " && k == 2", "*p")

def renderFrame (b : Behavior) : String :=
  let (name, condition, writes) := frame b
  String.intercalate "\n" [
    "    behavior " ++ name ++ ":",
    "        assumes " ++ condition ++ ";",
    "        assigns " ++ writes ++ ";"]

def stateRules : String :=
  String.intercalate "\n" ([
    r"/*@ requires \valid(p) && \valid(readback);",
    r"    requires \separated(p,readback);",
    r"    requires \initialized(p) && \initialized(readback);",
    "    assigns *p, *readback;"] ++
    clauses.map (fun c => "    ensures " ++ render c ++ ";") ++
    behaviors.map renderFrame ++
    ["    complete behaviors;", "    disjoint behaviors;", "*/"])

def main : IO Unit := IO.println (logicRules ++ "\n" ++ stateRules)
