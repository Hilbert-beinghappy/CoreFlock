import LeaseBridge

open Lease

def cells : List Cell := List.finRange 13

def numbers (f : Cell → Nat) : String :=
  String.intercalate " " (cells.map fun i => toString (f i))

/-- Emit only non-default entries. Each row is a separate logic definition. -/
def rowRule (i : Cell) : String :=
  let fallback := pack (i.val, 10)
  let pairs := cells.filterMap fun j =>
    if table i j = fallback then none else
      some ("k == " ++ toString j.val ++ " ? " ++ toString (table i j) ++ " : ")
  "    logic integer cf_lease_row_" ++ toString i.val ++ "(integer k) = " ++
    String.join pairs ++ toString fallback ++ ";"

def selectRow (ids : List Cell) : String :=
  ids.foldr (fun i rest =>
    "m == " ++ toString i.val ++ " ? cf_lease_row_" ++ toString i.val ++ "(k) : " ++ rest)
    "16*m + 10"

def logicRules : String :=
  let phases := cells.foldr (fun i rest =>
    if phaseTable i = 0 then rest else
      "m == " ++ toString i.val ++ " ? " ++ toString (phaseTable i) ++ " : " ++ rest) "0"
  let last := toString Ledger.limit
  String.intercalate "\n" (["/*@ logic integer cf_lease_phase(integer m) = " ++ phases ++ ";"] ++
    cells.map rowRule ++ [
    "    logic integer cf_lease_code(integer m, integer k) =",
    "        m < 7 ? (" ++ selectRow (cells.take 7) ++ ") :",
    "                (" ++ selectRow (cells.drop 7) ++ ");",
    "    logic integer cf_lease_op(integer m, integer k) = cf_lease_code(m,k) % 16;",
    "    logic integer cf_lease_mode(integer m, integer b, integer k) =",
    "        k == 8 && m == 8 && b == " ++ last ++ " ? 12 : cf_lease_code(m,k) / 16;",
    "    logic integer cf_lease_boot(integer b, integer k) = k == 9 ? b + 1 : b;",
    "    logic integer cf_lease_gen(integer g, integer op) = op == 0 ? g + 1 : g;",
    "    logic integer cf_lease_seq(integer n, integer op) = op == 0 ? 0 : (op == 4 ? n + 1 : n);",
    "    logic integer cf_lease_size(integer op) = op == 0 ? 4 : 0;",
    "    logic integer cf_lease_used(integer u, integer op, integer p) =",
    "        p == 0 ? 0 : (op == 0 ? 4 : u);",
    "    predicate cf_lease_window(integer b, integer k) =",
    "        b < " ++ last ++ " || (b == " ++ last ++ " && 5 <= k && k <= 8);",
    "    predicate cf_lease_room(integer g, integer n, integer op) =",
    "        (op != 0 || g < " ++ last ++ ") && (op != 4 || n < " ++ last ++ ");",
    "    predicate cf_lease_commit(integer m, integer b, integer g, integer n,",
    "                              integer k, integer eb, integer eg, integer ev) =",
    "        ev == 1 && eb == b && eg == g && cf_lease_window(b,k) &&",
    "        cf_lease_room(g,n,cf_lease_op(m,k)) && (cf_lease_mode(m,b,k) != m || k == 9);",
    "*/"])

def fields : List (String × String) :=
  let op := r"cf_lease_op(\old(s->mode),e.kind)"
  [("mode", r"cf_lease_mode(\old(s->mode),\old(s->boot),e.kind)"),
   ("boot", r"cf_lease_boot(\old(s->boot),e.kind)"),
   ("slot.phase", "cf_lease_phase(s->mode)"),
   ("slot.gen", r"cf_lease_gen(\old(s->slot.gen)," ++ op ++ ")"),
   ("slot.seq", r"cf_lease_seq(\old(s->slot.seq)," ++ op ++ ")"),
   ("slot.used", r"cf_lease_used(\old(s->slot.used)," ++ op ++ ",s->slot.phase)")]

def frame (old : Bool) : String :=
  let eqs := fields.map fun (name, rhs) =>
    let f := "s->" ++ name
    f ++ " == " ++ (if old then r"\old(" ++ f ++ ")" else rhs)
  "(" ++ String.intercalate " &&\n        " eqs ++ ")"

def render : Clause → String
  | .status => r"\result == 0 || \result == 1"
  | .decision =>
    r"(\result == 1) <==> cf_lease_commit(\old(s->mode),\old(s->boot)," ++
    r"\old(s->slot.gen),\old(s->slot.seq),e.kind,e.boot,e.gen,e.evidence)"
  | .refusal => r"\result == 0 ==> " ++ frame true
  | .success => r"\result == 1 ==> " ++ frame false

def stateRules : String :=
  String.intercalate "\n" ([
    r"/*@ requires \valid(s);",
    "    requires s->mode <= 12 && s->boot > 0;",
    "    requires s->slot.phase == cf_lease_phase(s->mode) && s->slot.phase <= 6;",
    "    requires s->slot.used <= 4 && ((s->slot.phase == 0) <==> (s->slot.used == 0));",
    "    requires s->slot.phase == 0 || s->slot.gen > 0;",
    "    assigns *s;"] ++ clauses.map (fun c => "    ensures " ++ render c ++ ";") ++ ["*/"])

def main (args : List String) : IO Unit := do
  match args with
  | [] => IO.println (logicRules ++ "\n" ++ stateRules)
  | ["--table"] => for i in cells do IO.println (numbers (table i))
  | ["--phase"] => IO.println (numbers phaseTable)
  | _ => throw (IO.userError "expected no arguments, --table or --phase")
