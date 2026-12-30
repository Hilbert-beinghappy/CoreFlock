import Std
namespace Swap

structure Pool where
  boot : Nat := 1
  txn : Nat := 0
  p : Nat := 0
  frozen : Bool := false
  rev : Bool := false
  a0 : Nat := 16909060
  a2 : Nat := 0
  b0 : Nat := 555885348
  b2 : Nat := 0
  ga : Nat := 1
  ha : Nat := 0
  gb : Nat := 1
  hb : Nat := 0
  deriving DecidableEq, Repr

def X := 16909060
def Y := 555885348
def top := 4294967295
def ax (s : Pool) := if s.rev then s.a2 else s.a0
def bx (s : Pool) := if s.rev then s.b2 else s.b0
def authority (s : Pool) := if s.rev then (bx s, ax s) else (ax s, bx s)
def putA (s : Pool) (v : Nat) :=
  if s.rev then {s with a0 := v} else {s with a2 := v}
def putB (s : Pool) (v : Nat) :=
  if s.rev then {s with b0 := v} else {s with b2 := v}

def advance (p op : Nat) : Option Nat :=
  if 1 ≤ op ∧ op ≤ 9 ∧ op = p+1 then some op
  else if op = 10 ∧ (p = 9 ∨ 11 ≤ p ∧ p ≤ 15) then some (p+10 - (if p = 9 then 9 else 0))
  else if op = 11 ∧ (p = 10 ∨ 21 ≤ p ∧ p ≤ 25) then some 0
  else if op = 12 ∧ 1 ≤ p ∧ p ≤ 5 then some (p+10)
  else none

def commit (s : Pool) (op p : Nat) : Pool :=
  let t := {s with p := p}
  match op with
  | 1 => if s.rev then {t with txn := s.txn+1, ga := s.ga+1}
         else {t with txn := s.txn+1, ha := s.ha+1}
  | 2 => if s.rev then {t with gb := s.gb+1} else {t with hb := s.hb+1}
  | 3 => putA t (bx s % 65536)
  | 4 => putA t (bx s)
  | 5 => putB t (ax s)
  | 8 => {t with rev := !s.rev}
  | 11 => putB (putA t 0) 0
  | _ => t

def valid (s : Pool) (op boot tid proof : Nat) : Prop :=
  s.frozen = false ∧ proof = 1 ∧ boot = s.boot ∧ tid ≤ top ∧
  tid = s.txn + (if op = 1 then 1 else 0) ∧
  (op = 1 → (if s.rev then s.ga else s.ha) < top) ∧
  (op = 2 → (if s.rev then s.gb else s.hb) < top)

instance (s : Pool) (op b i e : Nat) : Decidable (valid s op b i e) := by
  unfold valid
  infer_instance

def step (s : Pool) (op b i e : Nat) : Nat × Pool :=
  if valid s op b i e then
    if op = 14 ∧ s.boot < top then (1, {s with boot := s.boot+1, frozen := true})
    else if (op = 13 ∧ 6 ≤ s.p ∧ s.p ≤ 9) ∨ (op = 15 ∧ s.p = 0) then (2,s)
    else match advance s.p op with
      | some p => (1, commit s op p)
      | none => (0,s)
  else (0,s)

def bill (p : Nat) (f b : Bool) : List Nat :=
  if f then [0,0,0,0,12]
  else if p = 0 ∨ (b ∧ (p = 1 ∨ p = 11 ∨ p = 21)) then [4,0,8,0,0]
  else if p ≤ 7 then [0,4,8,0,0]
  else if b ∧ p = 8 then [0,0,12,0,0]
  else [0,0,8,4,0]

def flight (p : Nat) :=
  if p = 2 ∨ p = 3 ∨ p = 12 ∨ p = 13 then 3 else if p = 4 ∨ p = 14 then 2 else 0

def report (r : Nat) (s : Pool) : List Nat :=
  [r,s.boot,s.txn,s.p,s.frozen.toNat,flight s.p,
   if s.rev then 5 else 0,if s.rev then 2 else 3,
   if 4 ≤ s.p ∧ s.p ≤ 7 then 1 else 0,if 5 ≤ s.p ∧ s.p ≤ 7 then 1 else 0,
   s.a0,286397204,s.a2,s.b0,825373492,s.b2,s.ga,s.ha,s.gb,s.hb] ++
   bill s.p s.frozen false ++ bill s.p s.frozen true ++
   [if s.p ≠ 0 ∨ s.frozen then 1 else 0,if 8 ≤ s.p ∧ s.p ≤ 10 ∧ !s.frozen then 1 else 0]

theorem conserved (p : Nat) (f b : Bool) : (bill p f b).sum = 12 := by
  unfold bill
  (repeat' split) <;> rfl

theorem quarantine (p : Nat) (b : Bool) : bill p true b = [0,0,0,0,12] := rfl

theorem refusal (s : Pool) (op b i e : Nat) (h : (step s op b i e).1 ≠ 1) :
    (step s op b i e).2 = s := by
  revert h
  unfold step
  (repeat' split) <;> simp

theorem invalid (s : Pool) (op b i e : Nat) (h : ¬ valid s op b i e) :
    step s op b i e = (0,s) := by simp [step,h]

theorem frozen (s : Pool) (op b i e : Nat) (h : s.frozen = true) :
    step s op b i e = (0,s) := by apply invalid; simp [valid,h]

theorem stale (s : Pool) (op b i e : Nat) (h : b ≠ s.boot) :
    step s op b i e = (0,s) := by apply invalid; simp [valid,h]

theorem noWrap (s : Pool) (b i e : Nat) (h : s.txn = top) :
    step s 1 b i e = (0,s) := by
  apply invalid
  unfold valid
  simp only [h, ite_true]
  omega

theorem noCancel (p : Nat) (h : 6 ≤ p) : advance p 12 = none := by
  unfold advance
  (repeat' split) <;> first | omega | rfl

theorem drainFirst (p : Nat) (h : (advance p 11).isSome) :
    flight p = 0 ∧ (p = 10 ∨ 21 ≤ p ∧ p ≤ 25) := by
  simp [advance] at h
  unfold flight
  (repeat' split) <;> omega

theorem cancelFlight (p : Nat) (lo : 1 ≤ p) (hi : p ≤ 5) :
    flight (p+10) = flight p := by unfold flight; (repeat' split) <;> omega

theorem putASafe (s : Pool) (v : Nat) : authority (putA s v) = authority s := by
  cases h : s.rev <;> simp [putA, authority, ax, bx, h]

theorem putBSafe (s : Pool) (v : Nat) : authority (putB s v) = authority s := by
  cases h : s.rev <;> simp [putB, authority, ax, bx, h]

theorem publish (s : Pool) :
    authority (commit (commit (commit s 4 4) 5 5) 8 8) = authority s := by
  cases h : s.rev <;> simp [commit, putA, putB, authority, ax, bx, h]

theorem wipeSafe (s : Pool) : authority (commit s 11 0) = authority s := by
  cases h : s.rev <;> simp [commit, putA, putB, authority, ax, bx, h]

theorem noProof (s : Pool) (op b i e : Nat) (h : e ≠ 1) :
    step s op b i e = (0,s) := by apply invalid; simp [valid,h]

theorem noReuseA (s : Pool) (b i e : Nat)
    (h : (if s.rev then s.ga else s.ha) = top) :
    step s 1 b i e = (0,s) := by apply invalid; simp [valid,h]

theorem noReuseB (s : Pool) (b i e : Nat)
    (h : (if s.rev then s.gb else s.hb) = top) :
    step s 2 b i e = (0,s) := by apply invalid; simp [valid,h]

theorem publishOnly (p : Nat) (h : (advance p 8).isSome) : p = 7 := by
  simp [advance] at h
  omega

theorem abortDrains (p : Nat) (lo : 1 ≤ p) (hi : p ≤ 5) :
    advance p 12 = some (p+10) ∧ advance (p+10) 10 = some (p+20) ∧
    advance (p+20) 11 = some 0 := by
  have a : 11 ≤ p+10 ∧ p+10 ≤ 15 := by omega
  have b : 21 ≤ p+20 ∧ p+20 ≤ 25 := by omega
  have c : p+10 ≠ 9 := by omega
  simp [advance,lo,hi,a,b,c]

theorem finish : advance 8 9 = some 9 ∧ advance 9 10 = some 10 ∧
    advance 10 11 = some 0 := by decide

theorem lockAfterDecision (s : Pool) (b i e : Nat) (h : 6 ≤ s.p) :
    step s 12 b i e = (0,s) := by simp [step,noCancel s.p h]

theorem wipeBoth (s : Pool) :
    let t := commit s 11 0
    (if t.rev then t.a0 else t.a2) = 0 ∧ (if t.rev then t.b0 else t.b2) = 0 := by
  cases h : s.rev <;> simp [commit, putA, putB, h]

end Swap
