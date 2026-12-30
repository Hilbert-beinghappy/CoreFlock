import Bytes
import Use

namespace Lifetime

structure Input where
  slot : Nat
  op : Nat
  kind : Nat
  gen : Nat
  seq : Nat
  index : Nat
  value : Nat
  owner : Nat
  revision : Nat
  deriving DecidableEq, Repr

def principal (i g : Nat) : Nat :=
  match i, g with
  | 0, 1 => 1
  | 0, 2 => 2
  | 1, 1 => 3
  | _, _ => 0

def lengthOf (i g : Nat) : Nat :=
  match i, g with
  | 0, 1 => 3
  | 0, 2 | 1, 1 => 4
  | _, _ => 0

def version (i g t : Nat) : Nat :=
  match i, g with
  | 0, 1 => if t < 20 then 1 else 2
  | 0, 2 => if t < 40 then 1 else 2
  | 1, 1 => 1
  | _, _ => 0

def scope (i g t : Nat) : Use.Scope := ⟨i, principal i g, version i g t, t⟩

def evidence (a : Input) : Use.Evidence :=
  ⟨a.slot, a.owner, a.gen, a.revision, lengthOf a.slot a.gen, a.value, a.seq, a.kind⟩

/-- Caller identity is checked against the local allocation, never inferred
    from a request's claimed generation. Cleanup uses supervisor receipts. -/
def authorized (s : Ledger.Slot) (t : Nat) (a : Input) : Bool :=
  let reserve := a.op == 0 && a.kind == 0
  let g := if reserve then s.gen + 1 else s.gen
  let c := scope a.slot g t
  let user := reserve || (a.op == 0 && (a.kind == 1 || a.kind == 4)) ||
              (a.op == 1 && (a.kind == 0 || a.kind == 1))
  let active := c.revision == 1 && (a.slot == 0 || decide (t < 50))
  c.owner != 0 && a.owner == c.owner && a.revision == c.revision &&
    (!reserve || (decide (s.gen < Ledger.limit) && a.value == lengthOf a.slot g)) &&
    (!user || active)

def monitor (c : Bytes.Cell) (u : Use.Scope) (e : Use.Evidence) : Bytes.Outcome :=
  let k := Use.verdict c.slot u e
  if k = 6 ∨ k = 7 then
    let r := Bytes.operate c 0 ⟨k, c.slot.gen, c.slot.seq, 0, 0⟩
    ⟨k, r.readback, r.cell⟩
  else ⟨k, Ledger.limit, c⟩

def act (c : Bytes.Cell) (t : Nat) (a : Input) : Bytes.Outcome :=
  if a.op = 2 then
    if a.index = t then monitor c (scope a.slot c.slot.gen t) (evidence a)
    else ⟨0, Ledger.limit, c⟩
  else if authorized c.slot t a then
    Bytes.operate c a.op ⟨a.kind, a.gen, a.seq, a.index, a.value⟩
  else ⟨0, Ledger.limit, c⟩

def step (b : Bytes.Pool) (t : Nat) (a : Input) : Bytes.Pool × Nat × Nat :=
  match a.slot with
  | 0 =>
    let r := act b.left t a
    (⟨r.cell, b.right⟩, r.ok, r.readback)
  | 1 =>
    let r := act b.right t a
    (⟨b.left, r.cell⟩, r.ok, r.readback)
  | _ => (b, 0, Ledger.limit)

def count (b : Bytes.Pool) := Ledger.totals ⟨b.left.slot,b.right.slot⟩

def run (b : Bytes.Pool) (t : Nat) : List Input → Bytes.Pool
  | [] => b
  | a :: xs => run (step b t a).1 (t + 1) xs

theorem sends (c : Bytes.Cell) (k : Nat) (a : Use.live c.slot) (h : k = 6 ∨ k = 7) :
    let r := Bytes.operate c 0 ⟨k,c.slot.gen,c.slot.seq,0,0⟩
    r.ok = 1 ∧ r.cell.slot = Use.issue c.slot k ∧ r.cell.payload = c.payload ∧
    r.cell.wiped = false := by
  rcases a with idle | busy <;> rcases h with rfl | rfl <;>
    simp_all [Bytes.operate, Bytes.advance, Bytes.gate, Bytes.event, Use.issue,
      Ledger.accepts, Ledger.matchesTag, Ledger.route]

theorem monitorExact (c : Bytes.Cell) (u : Use.Scope) (e : Use.Evidence) :
    let r := monitor c u e
    r.ok = Use.verdict c.slot u e ∧ r.cell.slot = Use.result c.slot u e ∧
    r.cell.payload = c.payload := by
  by_cases h : Use.verdict c.slot u e = 6 ∨ Use.verdict c.slot u e = 7
  · have a : Use.live c.slot := by
      rcases h with x | x
      · exact ((Use.classified c.slot u e).2.2.1.mp x).1.1
      · exact ((Use.classified c.slot u e).2.2.2.mp x).1.1
    have yes := sends c _ a h
    simp only [monitor, ite_eq_left h]
    exact ⟨True.intro, yes.2.1, yes.2.2.1⟩
  · simp [monitor, Use.result, Use.issue, h]

theorem noRetainedUse (c : Bytes.Cell) (u : Use.Scope) (e : Use.Evidence)
    (h : Use.verdict c.slot u e ≠ 0) :
    Use.excess (monitor c u e).cell.slot u e = 0 := by
  rw [(monitorExact c u e).2.1]
  exact Use.settled c.slot u e h

theorem monitorSafe (c : Bytes.Cell) (u : Use.Scope) (e : Use.Evidence) (h : Bytes.safe c) :
    Bytes.safe (monitor c u e).cell := by
  dsimp only [monitor]
  split
  · exact Bytes.operateSafe _ _ _ h
  · exact h

theorem actSafe (c : Bytes.Cell) (t : Nat) (a : Input) (h : Bytes.safe c) :
    Bytes.safe (act c t a).cell := by
  unfold act
  split
  · split
    · exact monitorSafe _ _ _ h
    · exact h
  · split
    · exact Bytes.operateSafe _ _ _ h
    · exact h

def safe (b : Bytes.Pool) := Bytes.safe b.left ∧ Bytes.safe b.right

theorem stepSafe (b : Bytes.Pool) (t : Nat) (a : Input) (h : safe b) : safe (step b t a).1 := by
  unfold step
  split
  · exact ⟨actSafe _ _ _ h.1, h.2⟩
  · exact ⟨h.1, actSafe _ _ _ h.2⟩
  · exact h

theorem neighbor (b : Bytes.Pool) (t : Nat) (a : Input) :
    (a.slot ≠ 0 → (step b t a).1.left = b.left) ∧
    (a.slot ≠ 1 → (step b t a).1.right = b.right) := by
  unfold step
  split <;> simp_all

theorem runSafe (b : Bytes.Pool) (t : Nat) (xs : List Input) (h : safe b) :
    safe (run b t xs) := by
  induction xs generalizing b t with
  | nil => exact h
  | cons a xs ih => exact ih _ _ (stepSafe b t a h)

/-- The five counters are F, P, L, D, Q. H and K are both zero. -/
theorem budget (xs : List Input) :
    let b := run Bytes.initial 1 xs
    (count b).sum = 8 ∧ 48 = 40 + (count b).sum := by
  have h := runSafe Bytes.initial 1 xs ⟨Bytes.initialSafe, Bytes.initialSafe⟩
  have eq : (count (run Bytes.initial 1 xs)).sum = 8 :=
    Ledger.conservation _ ⟨h.1.1, h.2.1⟩
  exact ⟨eq, by rw [eq]⟩

def logical (i x : Nat) := 4 * i + x
def physical (i x : Nat) := 24 * i + 16 + x

def control (i y : Nat) : Prop :=
  24 * i ≤ y ∧ y < 24 * i + 16 ∨ 24 * i + 20 ≤ y ∧ y < 24 * i + 24

theorem bases : logical 0 0 = 0 ∧ logical 1 0 = 4 ∧
    physical 0 0 = 16 ∧ physical 1 0 = 40 ∧ 2 * (16 + 4) = 40 := by decide

theorem layout (i j x y : Nat) (hi : i < 2) (_hj : j < 2) (hx : x < 4) (hy : y < 4) :
    logical i x < 8 ∧ physical i x < 48 ∧ ¬control j (physical i x) ∧
    (logical i x = logical j y ↔ i = j ∧ x = y) ∧
    (physical i x = physical j y ↔ i = j ∧ x = y) := by
  unfold control logical physical
  omega

theorem exactCover (z : Nat) (hz : z < 48) :
    (control 0 z ∨ control 1 z) ↔ ¬(16 ≤ z ∧ z < 20 ∨ 40 ≤ z ∧ z < 44) := by
  unfold control
  omega

/-- Independent checkpoints for the fixed acceptance trace. Only "a" is input. -/
structure Point where
  a : Input
  b : Bytes.Pool
  code : Nat
  readback : Nat

def point (a : Input) (l r : Bytes.Cell) (code : Nat) (readback : Nat := Ledger.limit) : Point :=
  ⟨a, ⟨l,r⟩, code, readback⟩

def first (p q x : Nat) : Bytes.Cell := ⟨⟨p,1,q,3⟩,⟨0,0,x,0⟩,false⟩
def second (p q x : Nat) : Bytes.Cell := ⟨⟨p,2,q,4⟩,⟨0,0,x,0⟩,false⟩
def cold (p q x : Nat) : Bytes.Cell := ⟨⟨p,1,q,4⟩,⟨0,0,0,x⟩,false⟩
def free (g q : Nat) : Bytes.Cell := ⟨⟨0,g,q,0⟩,Bytes.zero,false⟩
def wiped (c : Bytes.Cell) : Bytes.Cell := {c with payload := Bytes.zero, wiped := true}

def script : List Point :=
  let z := Bytes.empty
  let busy := first 3 1 201
  let hold := cold 2 1 77
  let waiting := first 5 1 201
  let drain := first 4 1 201
  let next := second 3 1 0
  let lost := second 6 1 49
  let released := free 2 1
  [point ⟨0,0,0,1,0,0,3,2,1⟩ z z 0,
   point ⟨0,0,0,1,0,0,3,1,1⟩ (first 1 0 0) z 1,
   point ⟨0,0,1,1,0,0,0,1,1⟩ (first 2 0 0) z 1,
   point ⟨0,2,1,1,1,4,100,1,1⟩ (first 2 0 0) z 1,
   point ⟨0,0,4,1,1,0,0,1,1⟩ (first 3 1 0) z 1,
   point ⟨0,1,1,1,1,2,201,1,1⟩ busy z 1,
   point ⟨0,1,1,1,1,3,99,1,1⟩ busy z 0,
   point ⟨1,0,0,1,0,0,4,3,1⟩ busy (cold 1 0 0) 1,
   point ⟨1,0,1,1,0,0,0,3,1⟩ busy (cold 2 0 0) 1,
   point ⟨1,2,1,1,1,10,50,3,1⟩ busy (cold 2 0 0) 1,
   point ⟨1,0,4,1,1,0,0,3,1⟩ busy (cold 3 1 0) 1,
   point ⟨1,1,1,1,1,3,77,3,1⟩ busy (cold 3 1 77) 1,
   point ⟨1,1,0,1,1,3,0,1,1⟩ busy (cold 3 1 77) 0,
   point ⟨1,2,1,1,1,14,50,1,1⟩ busy (cold 3 1 77) 0,
   point ⟨1,1,0,1,1,3,0,3,1⟩ busy (cold 3 1 77) 1 77,
   point ⟨1,0,5,1,1,0,0,3,1⟩ busy hold 1,
   point ⟨0,2,0,1,1,17,100,1,2⟩ busy hold 0,
   point ⟨0,1,0,1,1,2,0,1,1⟩ busy hold 1 201,
   point ⟨0,2,1,1,1,19,100,1,1⟩ busy hold 1,
   point ⟨0,2,0,1,1,20,100,1,2⟩ waiting hold 6,
   point ⟨0,2,1,1,1,21,100,1,1⟩ waiting hold 0,
   point ⟨0,1,0,1,1,2,0,1,2⟩ waiting hold 0,
   point ⟨0,1,2,1,1,0,0,1,2⟩ waiting hold 0,
   point ⟨0,0,5,1,1,0,0,1,2⟩ drain hold 1,
   point ⟨0,0,8,1,1,0,0,1,2⟩ drain hold 0,
   point ⟨0,1,2,1,1,0,0,1,2⟩ (wiped drain) hold 1,
   point ⟨0,0,8,1,1,0,0,1,2⟩ (free 1 1) hold 1,
   point ⟨0,0,8,1,1,0,0,1,2⟩ (free 1 1) hold 0,
   point ⟨0,0,0,2,0,0,4,1,1⟩ (free 1 1) hold 0,
   point ⟨0,0,0,2,0,0,4,2,1⟩ (second 1 0 0) hold 1,
   point ⟨0,0,1,2,0,0,0,2,1⟩ (second 2 0 0) hold 1,
   point ⟨0,2,0,1,1,32,100,1,1⟩ (second 2 0 0) hold 0,
   point ⟨0,2,1,2,1,33,100,2,1⟩ (second 2 0 0) hold 1,
   point ⟨0,0,4,2,1,0,0,2,1⟩ next hold 1,
   point ⟨0,1,0,2,1,2,0,2,1⟩ next hold 1 0,
   point ⟨0,1,0,2,1,3,0,2,1⟩ next hold 1 0,
   point ⟨0,1,1,1,1,2,77,2,1⟩ next hold 0,
   point ⟨0,1,1,2,1,2,49,2,1⟩ (second 3 1 49) hold 1,
   point ⟨0,1,0,2,1,2,0,2,1⟩ (second 3 1 49) hold 1 49,
   point ⟨0,2,3,2,2,40,0,2,2⟩ lost hold 7,
   point ⟨0,0,8,2,1,0,0,2,2⟩ lost hold 0,
   point ⟨0,1,2,2,1,0,0,2,2⟩ lost hold 0,
   point ⟨0,0,9,2,1,0,0,2,2⟩ (second 4 1 49) hold 1,
   point ⟨0,1,2,2,1,0,0,2,2⟩ (wiped (second 4 1 49)) hold 1,
   point ⟨0,0,8,2,1,0,0,2,2⟩ released hold 1,
   point ⟨1,0,4,1,2,0,0,3,1⟩ released (cold 3 2 77) 1,
   point ⟨1,1,0,1,2,3,0,3,1⟩ released (cold 3 2 77) 1 77,
   point ⟨1,0,5,1,2,0,0,3,1⟩ released (cold 2 2 77) 1,
   point ⟨1,2,1,1,1,49,50,3,1⟩ released (cold 2 2 77) 1,
   point ⟨1,2,1,1,1,50,50,3,1⟩ released (cold 4 2 77) 6,
   point ⟨1,0,8,1,2,0,0,3,1⟩ released (cold 4 2 77) 0,
   point ⟨1,1,2,1,2,0,0,3,1⟩ released (wiped (cold 4 2 77)) 1,
   point ⟨1,0,8,1,2,0,0,3,1⟩ released (free 1 2) 1]

def finalPool : Bytes.Pool := ⟨free 2 1,free 1 2⟩

def certify (b : Bytes.Pool) (t : Nat) : List Point → Bool
  | [] => decide (b = finalPool)
  | p :: rest =>
    decide (step b t p.a = (p.b,p.code,p.readback)) && certify p.b (t+1) rest

theorem continuous (b : Bytes.Pool) (t : Nat) (xs : List Point)
    (h : certify b t xs = true) : run b t (xs.map Point.a) = finalPool := by
  induction xs generalizing b t with
  | nil => simpa [certify, run] using h
  | cons p xs ih =>
    simp only [certify, Bool.and_eq_true, decide_eq_true_eq] at h
    simp only [List.map_cons, run, h.1]
    exact ih _ _ h.2

theorem checked : certify Bytes.initial 1 script = true := by decide

theorem closed : run Bytes.initial 1 (script.map Point.a) = finalPool :=
  continuous _ _ _ checked

theorem restored : count (run Bytes.initial 1 (script.map Point.a)) = [8,0,0,0,0] := by
  rw [closed]
  decide

theorem missedRevoke :
    let l := first 3 1 201
    let r := cold 2 1 77
    let a : Input := ⟨0,2,0,1,1,20,100,1,2⟩
    let u := scope 0 1 20
    count ⟨l,r⟩ = [0,0,8,0,0] ∧ Use.excess l.slot u (evidence a) = 4 ∧
    Use.offset l.slot u (evidence a) = 0 ∧ count (step ⟨l,r⟩ 20 a).1 = [0,0,4,4,0] := by decide

theorem staleOwner :
    let c := cold 3 1 77
    act c 13 ⟨1,1,0,1,1,3,0,1,1⟩ = ⟨0,Ledger.limit,c⟩ ∧
    act c 15 ⟨1,1,0,1,1,3,0,3,1⟩ = ⟨1,77,c⟩ := by decide

theorem prematureRelease :
    let c := first 4 1 201
    act c 25 ⟨0,0,8,1,1,0,0,1,2⟩ = ⟨0,Ledger.limit,c⟩ ∧
    act (wiped c) 27 ⟨0,0,8,1,1,0,0,1,2⟩ = ⟨1,Ledger.limit,free 1 1⟩ := by decide

end Lifetime
