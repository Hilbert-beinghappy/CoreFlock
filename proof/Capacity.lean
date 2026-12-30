import Range

namespace Capacity

abbrev rootBytes : Nat := 4294967296
abbrev held : Nat := 536870912
abbrev control : Nat := 134217728
abbrev base : Nat := held + control
abbrev ceiling : Nat := rootBytes - held
abbrev supply : Nat := rootBytes - base
abbrev reduced : Nat := 1207959552

structure Command where
  op : Nat
  owner : Nat
  epoch : Nat
  x : Nat
  deriving DecidableEq, Repr

inductive Phase where
  | reserved | live | waiting | drained
  deriving DecidableEq, Repr

structure Entry where
  owner : Nat
  epoch : Nat
  span : Range.Span
  phase : Phase
  view : Bool
  deriving DecidableEq, Repr

structure Pool where
  epoch : Nat
  cap : Nat
  free : Range.Span
  stack : List Entry
  deriving DecidableEq, Repr

structure Change where
  reason : Nat
  pool : Pool
  deriving DecidableEq, Repr

def initial : Pool := ⟨1,ceiling,⟨base,rootBytes⟩,[]⟩

def charge : List Entry → Nat
  | [] => 0
  | e :: rest => Range.bytes e.span + charge rest

def byPhase (p : Phase) : List Entry → Nat
  | [] => 0
  | e :: rest => (if e.phase = p then Range.bytes e.span else 0) + byPhase p rest

def committed (s : Pool) := control + charge s.stack

def old (s : Pool) := charge (s.stack.filter fun e => decide (e.epoch < s.epoch))

def report (t : Change) : List Nat :=
  let s := t.pool
  [if t.reason = 0 then 1 else 0, t.reason, s.epoch, s.cap, Range.bytes s.free, held,
   byPhase .reserved s.stack, control + byPhase .live s.stack,
   byPhase .waiting s.stack + byPhase .drained s.stack, 0, 0, committed s,
   committed s - s.cap, old s, (s.stack.filter Entry.view).length]

/-- Each allocation ends where its successor begins. Views own no spans. -/
def chain (hi : Nat) : List Entry → Bool
  | [] => base == hi
  | e :: rest =>
    decide (e.span.lo < e.span.hi ∧ e.span.hi = hi) && chain e.span.lo rest

def balanced (s : Pool) : Bool :=
  chain s.free.lo s.stack && decide (s.free.lo ≤ rootBytes ∧ s.free.hi = rootBytes ∧
    s.stack.length ≤ 2 ∧ 1 ≤ s.epoch ∧ s.epoch ≤ Range.max64 ∧ control ≤ s.cap ∧
    s.cap ≤ ceiling ∧ Range.bytes s.free + held + committed s = rootBytes)

theorem exactCover (xs : List Entry) (hi : Nat) (h : chain hi xs = true) :
    base + charge xs = hi := by
  induction xs generalizing hi with
  | nil => simpa [chain, charge] using h
  | cons e xs ih =>
    simp only [chain, Bool.and_eq_true, decide_eq_true_eq] at h
    have prior := ih e.span.lo h.2
    rw [charge, Range.bytes]
    omega

theorem phaseSum (xs : List Entry) :
    byPhase .reserved xs + byPhase .live xs + byPhase .waiting xs +
      byPhase .drained xs = charge xs := by
  induction xs with
  | nil => rfl
  | cons e xs ih =>
    cases h : e.phase <;> simp [byPhase, charge, h] <;> omega

theorem conservation (s : Pool) (h : chain s.free.lo s.stack = true)
    (lo : s.free.lo ≤ rootBytes) (hi : s.free.hi = rootBytes) :
    Range.bytes s.free + held + byPhase .reserved s.stack + (control + byPhase .live s.stack) +
      (byPhase .waiting s.stack + byPhase .drained s.stack) = rootBytes := by
  have exactSize := exactCover _ _ h
  have charges := phaseSum s.stack
  unfold base at exactSize
  rw [Range.bytes]
  omega

theorem noDoubleCharge (e : Entry) (v : Bool) (xs : List Entry) :
    charge ({e with view := v} :: xs) = charge (e :: xs) := rfl

def release (s : Pool) (part : Range.Span) (rest : List Entry) : Change :=
  match Range.merge part s.free with
  | none => ⟨3,s⟩
  | some f => ⟨0,{s with free := f, stack := rest}⟩

def cancel (s : Pool) (e : Entry) (xs : List Entry) (n : Nat) : Change :=
  if n = 0 then release s e.span xs
  else
    match Range.carve e.span n 1 with
    | none => ⟨3,s⟩
    | some p => release s p.right ({e with span := p.body, phase := .waiting} :: xs)

def update (s : Pool) (a : Command) (e : Entry) (xs : List Entry) : Change :=
  let save := fun (next : Entry) => Change.mk 0 {s with stack := next :: xs}
  if a.owner ≠ e.owner ∨ a.epoch ≠ e.epoch then ⟨3,s⟩
  else if a.op = 3 ∧ e.phase = .reserved then cancel s e xs a.x
  else if a.x ≠ 0 then ⟨3,s⟩
  else
    match a.op, e.phase, e.view with
    | 2, .reserved, false => save {e with phase := .live}
    | 3, .live, _ => save {e with phase := .waiting}
    | 4, .waiting, false => save {e with phase := .drained}
    | 5, .drained, false => release s e.span xs
    | 6, .live, false => save {e with view := true}
    | 7, .live, true | 7, .waiting, true => save {e with view := false}
    | _, _, _ => ⟨3,s⟩

def reserve (s : Pool) (a : Command) : Change :=
  if a.epoch ≠ s.epoch ∨ (a.owner ≠ 1 ∧ a.owner ≠ 2) ∨ a.x = 0 then ⟨3,s⟩
  else
    match Range.carve s.free a.x 1 with
    | none => ⟨1,s⟩
    | some p =>
      if committed s + a.x > s.cap then ⟨2,s⟩
      else
        let e : Entry := ⟨a.owner,a.epoch,p.body,.reserved,false⟩
        ⟨0,{s with free := p.right, stack := e :: s.stack}⟩

def step (s : Pool) (a : Command) : Change :=
  match a.op with
  | 0 => if a.owner = 0 ∧ a.epoch = s.epoch ∧ a.x = 0 then ⟨0,s⟩ else ⟨3,s⟩
  | 1 => reserve s a
  | 8 =>
    if a.owner = 0 ∧ a.epoch = s.epoch + 1 ∧ a.epoch ≤ Range.max64 ∧
        control ≤ a.x ∧ a.x ≤ ceiling then
      ⟨0,{s with epoch := a.epoch, cap := a.x}⟩
    else ⟨3,s⟩
  | _ =>
    match s.stack with
    | [] => ⟨3,s⟩
    | e :: xs => update s a e xs

theorem resizePreserves (s : Pool) (epoch cap : Nat) :
    let t := step s ⟨8,0,epoch,cap⟩
    t.pool.free = s.free ∧ t.pool.stack = s.stack ∧ committed t.pool = committed s := by
  simp only [step]
  split <;> exact ⟨rfl,rfl,rfl⟩

theorem overLimit (s : Pool) (a : Command) (h : committed s + a.x > s.cap) :
    (reserve s a).pool = s := by
  unfold reserve
  split
  · rfl
  · split
    · rfl
    · rfl

/-- Independent checkpoints. The interpreter consumes only the commands. -/
structure Point where
  a : Command
  reason : Nat
  after : Pool

def one (owner epoch n : Nat) (phase : Phase) (view : Bool := false) : Pool :=
  let limit := if epoch = 2 then reduced else ceiling
  ⟨epoch,limit,⟨base+n,rootBytes⟩,[⟨owner,epoch,⟨base,base+n⟩,phase,view⟩]⟩

def debt (p : Phase) (v : Bool) : Pool :=
  {one 1 1 2147483648 p v with epoch := 2, cap := reduced}

def script : List Point :=
  let a := one 1 1 2147483648 .reserved
  let b := one 2 1 1610612736 .reserved
  let d := one 1 1 268435456 .waiting
  let short := one 1 1 (supply-1) .reserved
  let both : Pool := ⟨1,ceiling,⟨rootBytes,rootBytes⟩,
    ⟨2,1,⟨rootBytes-1,rootBytes⟩,.reserved,false⟩ :: short.stack⟩
  let shared := one 1 1 2147483648 .live true
  let tight := {initial with epoch := 2, cap := reduced}
  let paid := one 2 2 1073741824 .reserved
  let last := one 2 2 1 .waiting
  let pair : Pool := ⟨2,reduced,⟨base+1073741824,rootBytes⟩,
    ⟨1,2,⟨base+1,base+1073741824⟩,.reserved,false⟩ :: last.stack⟩
  [⟨⟨0,0,1,0⟩,0,initial⟩, ⟨⟨1,1,1,2147483648⟩,0,a⟩, ⟨⟨1,2,1,1610612736⟩,1,a⟩,
   ⟨⟨3,1,1,268435456⟩,0,d⟩, ⟨⟨5,1,1,0⟩,3,d⟩,
   ⟨⟨4,1,1,0⟩,0,one 1 1 268435456 .drained⟩, ⟨⟨5,1,1,0⟩,0,initial⟩,
   ⟨⟨5,1,1,0⟩,3,initial⟩, ⟨⟨1,2,1,1610612736⟩,0,b⟩, ⟨⟨1,1,1,2147483648⟩,1,b⟩,
   ⟨⟨3,2,1,0⟩,0,initial⟩, ⟨⟨1,1,1,0⟩,3,initial⟩, ⟨⟨1,1,1,supply+1⟩,1,initial⟩,
   ⟨⟨1,1,1,supply⟩,0,one 1 1 supply .reserved⟩, ⟨⟨1,2,1,1⟩,1,one 1 1 supply .reserved⟩,
   ⟨⟨3,1,1,0⟩,0,initial⟩, ⟨⟨1,1,1,supply-1⟩,0,short⟩, ⟨⟨1,2,1,1⟩,0,both⟩,
   ⟨⟨3,1,1,0⟩,3,both⟩, ⟨⟨3,2,1,0⟩,0,short⟩, ⟨⟨3,1,1,0⟩,0,initial⟩,
   ⟨⟨1,1,1,2147483648⟩,0,a⟩, ⟨⟨2,1,1,0⟩,0,one 1 1 2147483648 .live⟩,
   ⟨⟨6,1,1,0⟩,0,shared⟩, ⟨⟨6,1,1,0⟩,3,shared⟩, ⟨⟨8,0,2,reduced⟩,0,debt .live true⟩,
   ⟨⟨1,2,1,1⟩,3,debt .live true⟩, ⟨⟨1,2,2,1⟩,2,debt .live true⟩,
   ⟨⟨3,1,2,0⟩,3,debt .live true⟩, ⟨⟨3,1,1,0⟩,0,debt .waiting true⟩,
   ⟨⟨4,1,1,0⟩,3,debt .waiting true⟩, ⟨⟨7,1,1,0⟩,0,debt .waiting false⟩,
   ⟨⟨4,1,1,0⟩,0,debt .drained false⟩, ⟨⟨1,2,2,1⟩,2,debt .drained false⟩,
   ⟨⟨5,1,1,0⟩,0,tight⟩, ⟨⟨1,2,2,1073741825⟩,2,tight⟩, ⟨⟨1,2,2,1073741824⟩,0,paid⟩,
   ⟨⟨1,1,2,1⟩,2,paid⟩, ⟨⟨3,2,2,1⟩,0,last⟩, ⟨⟨1,1,2,1073741823⟩,0,pair⟩,
   ⟨⟨3,1,2,0⟩,0,last⟩, ⟨⟨4,2,2,0⟩,0,one 2 2 1 .drained⟩, ⟨⟨5,2,2,0⟩,0,tight⟩,
   ⟨⟨8,0,3,ceiling⟩,0,{initial with epoch := 3}⟩, ⟨⟨1,2,3,supply⟩,0,one 2 3 supply .reserved⟩,
   ⟨⟨3,2,3,0⟩,0,{initial with epoch := 3}⟩]

def certify (s : Pool) : List Point → Bool
  | [] => decide (s = {initial with epoch := 3})
  | p :: rest =>
    decide (step s p.a = ⟨p.reason,p.after⟩) &&
      (balanced p.after && ((p.reason == 0 || decide (s = p.after)) && certify p.after rest))

def run (s : Pool) : List Command → Pool
  | [] => s
  | a :: rest => run (step s a).pool rest

theorem continuous (s : Pool) (xs : List Point) (h : certify s xs = true) :
    run s (xs.map Point.a) = {initial with epoch := 3} := by
  induction xs generalizing s with
  | nil => simpa [certify, run] using h
  | cons p xs ih =>
    simp only [certify, Bool.and_eq_true, decide_eq_true_eq] at h
    simp only [List.map_cons, run, h.1]
    exact ih p.after h.2.2.2

theorem checked : certify initial script = true := by decide

theorem closed : run initial (script.map Point.a) = {initial with epoch := 3} :=
  continuous _ _ checked

theorem orderedCompetition :
    (step (one 1 1 2147483648 .reserved) ⟨1,2,1,1610612736⟩).reason = 1 ∧
    (step (one 2 1 1610612736 .reserved) ⟨1,1,1,2147483648⟩).reason = 1 := by decide

theorem cancellation :
    let t := step (one 1 1 2147483648 .reserved) ⟨3,1,1,268435456⟩
    t.reason = 0 ∧ Range.bytes t.pool.free = 3355443200 ∧
      byPhase .waiting t.pool.stack = 268435456 := by decide

theorem shrinkAndHold :
    let s := debt .waiting true
    old s = 2147483648 ∧ committed s - s.cap = 1073741824 ∧
      step s ⟨4,1,1,0⟩ = ⟨3,s⟩ ∧ step s ⟨1,2,2,1⟩ = ⟨2,s⟩ := by decide

theorem oneByte :
    let s := one 2 2 1 .waiting
    (step s ⟨1,1,2,1073741823⟩).reason = 0 ∧ step s ⟨1,1,2,1073741824⟩ = ⟨2,s⟩ ∧
      step initial ⟨1,1,1,supply+1⟩ = ⟨1,initial⟩ := by decide

end Capacity
