import CellBridge

open Cell

def stepGate (wiped : String) : String :=
  "(op == 0 && e.index == 0 && (e.kind != 8 || " ++ wiped ++ " == 1))"

def routeExpr := r"cf_route(\old(c->slot.phase),e.kind)"

def decisionExpr : String :=
  String.intercalate "\n        " [
    r"(\result == 1) <==>",
    "((" ++ stepGate r"\old(c->wiped)" ++ " &&",
    r"  cf_tag(\old(c->slot.gen),\old(c->slot.seq),e.kind,e.gen,e.seq,e.value) &&",
    "  " ++ routeExpr ++ r" != \old(c->slot.phase)) ||",
    r" (op == 1 && cf_bytes_allow(\old(c->slot.phase),\old(c->slot.gen),",
    r"  \old(c->slot.seq),\old(c->slot.used),e.kind,e.gen,e.seq,e.index,e.value)))"]

def slotField (name update : String) : String :=
  let f := "c->slot." ++ name
  f ++ r" == (\result == 1 && op == 0 ? " ++ update ++ r" : \old(" ++ f ++ "))"

def render : Clause → String
  | .status => r"\result == 0 || \result == 1"
  | .decision => decisionExpr
  | .phase => slotField "phase" routeExpr
  | .gen => slotField "gen" "e.gen"
  | .seq => slotField "seq" "e.seq"
  | .used => slotField "used"
      r"(c->slot.phase == 0 ? 0 : (e.kind == 0 ? e.value : \old(c->slot.used)))"
  | .field i =>
    let f := "c->payload.b" ++ toString i.val
    f ++ r" == (op == 1 ? cf_bytes_out(\result,e.kind,e.index,e.value," ++
      toString i.val ++ r",\old(" ++ f ++ r")) : \old(" ++ f ++ "))"
  | .wiped =>
    r"c->wiped == (\result == 1 && op == 0 ? 0 :" ++ "\n" ++
    r"        (\result == 1 && op == 1 && e.kind == 2 ? 1 : \old(c->wiped)))"
  | .readback =>
    r"*readback == (\result == 1 && op == 1 && e.kind == 0 ?" ++ "\n" ++
    r"        cf_bytes_get(e.index,\old(c->payload.b0),\old(c->payload.b1)," ++ "\n" ++
    r"                     \old(c->payload.b2),\old(c->payload.b3)) : \old(*readback))"

/-- Frames follow delegated calls. The postconditions also cover refused calls. -/
def frame : Behavior → String × String × String
  | .blocked => ("blocked", "!" ++ stepGate "c->wiped" ++ " && op != 1", r"\nothing")
  | .step => ("control", stepGate "c->wiped", "c->slot, c->wiped")
  | .access => ("data", "op == 1", "c->payload, c->wiped, *readback")

def renderFrame (b : Behavior) : String :=
  let (name, condition, writes) := frame b
  String.intercalate "\n" [
    "    behavior " ++ name ++ ":",
    "        assumes " ++ condition ++ ";",
    "        assigns " ++ writes ++ ";"]

def stateRules : String :=
  String.intercalate "\n" ([
    r"/*@ requires \valid(c) && \valid(readback);",
    r"    requires \separated(c,readback);",
    r"    requires \initialized(c) && \initialized(readback);",
    "    requires *readback == " ++ toString Ledger.limit ++ ";",
    "    assigns *c, *readback;"] ++
    clauses.map (fun c => "    ensures " ++ render c ++ ";") ++
    behaviors.map renderFrame ++
    ["    complete behaviors;", "    disjoint behaviors;", "*/"])

def main : IO Unit := IO.println stateRules
