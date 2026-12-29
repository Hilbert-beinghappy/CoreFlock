import Ledger

namespace Bytes

structure Payload where
  b0 : Nat
  b1 : Nat
  b2 : Nat
  b3 : Nat
  deriving DecidableEq, Repr

structure Request where
  kind : Nat
  gen : Nat
  seq : Nat
  index : Nat
  value : Nat
  deriving DecidableEq, Repr

structure Reply where
  ok : Nat
  payload : Payload
  readback : Nat
  deriving DecidableEq, Repr

def zero : Payload := ⟨0, 0, 0, 0⟩

def good (p : Payload) : Prop :=
  p.b0 ≤ 255 ∧ p.b1 ≤ 255 ∧ p.b2 ≤ 255 ∧ p.b3 ≤ 255

def getByte (p : Payload) (i : Nat) : Nat :=
  if i = 0 then p.b0 else if i = 1 then p.b1 else if i = 2 then p.b2 else p.b3

def putByte (p : Payload) (i v : Nat) : Payload :=
  ⟨if i = 0 then v else p.b0, if i = 1 then v else p.b1,
   if i = 2 then v else p.b2, if i = 3 then v else p.b3⟩

def permits (s : Ledger.Slot) (e : Request) : Prop :=
  e.gen = s.gen ∧ e.seq = s.seq ∧
  ((s.phase = 3 ∧ e.index < s.used ∧ e.index < 4 ∧
      ((e.kind = 0 ∧ e.value = 0) ∨ (e.kind = 1 ∧ e.value ≤ 255))) ∨
   (s.phase = 4 ∧ e.kind = 2 ∧ e.index = 0 ∧ e.value = 0))

instance (s : Ledger.Slot) (e : Request) : Decidable (permits s e) := by
  unfold permits
  infer_instance

def access (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat) : Reply :=
  if permits s e then
    if e.kind = 0 then ⟨1, p, getByte p e.index⟩
    else if e.kind = 1 then ⟨1, putByte p e.index e.value, old⟩
    else ⟨1, zero, old⟩
  else ⟨0, p, old⟩

theorem byteWidth (p : Payload) (i : Nat) (h : good p) : getByte p i ≤ 255 := by
  unfold getByte
  split
  · exact h.1
  split
  · exact h.2.1
  split
  · exact h.2.2.1
  · exact h.2.2.2

theorem writeWidth (p : Payload) (i v : Nat) (h : good p) (hv : v ≤ 255) :
    good (putByte p i v) := by
  unfold good at h
  simp only [good, putByte]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> split <;> omega

theorem writeThenRead (p : Payload) (i v : Nat) (hi : i < 4) :
    getByte (putByte p i v) i = v := by
  have casesI : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 := by omega
  rcases casesI with rfl | rfl | rfl | rfl <;> rfl

theorem writeFrame (p : Payload) (i j v : Nat) (hj : j < 4) (hne : i ≠ j) :
    getByte (putByte p i v) j = getByte p j := by
  have casesJ : j = 0 ∨ j = 1 ∨ j = 2 ∨ j = 3 := by omega
  rcases casesJ with rfl | rfl | rfl | rfl <;> simp [getByte, putByte, hne]

theorem decision (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat) :
    (access s p e old).ok = (if permits s e then 1 else 0) := by
  unfold access
  split
  · split
    · rfl
    · split <;> rfl
  · rfl

theorem refusal (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat) (h : ¬permits s e) :
    access s p e old = ⟨0, p, old⟩ := by simp [access, h]

theorem stale (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat)
    (h : e.gen ≠ s.gen ∨ e.seq ≠ s.seq) : access s p e old = ⟨0, p, old⟩ := by
  apply refusal
  unfold permits
  omega

theorem deniedAfterRevocation (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat)
    (h : s.phase ≠ 3) (k : e.kind ≠ 2) : access s p e old = ⟨0, p, old⟩ := by
  apply refusal
  unfold permits
  omega

theorem readExact (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat)
    (h : permits s e) (k : e.kind = 0) :
    access s p e old = ⟨1, p, getByte p e.index⟩ := by simp [access, h, k]

theorem writeExact (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat)
    (h : permits s e) (k : e.kind = 1) :
    access s p e old = ⟨1, putByte p e.index e.value, old⟩ := by simp [access, h, k]

theorem eraseExact (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat)
    (h : permits s e) (k : e.kind = 2) :
    s.phase = 4 ∧ access s p e old = ⟨1, zero, old⟩ := by
  refine ⟨?_, by simp [access, h, k]⟩
  unfold permits at h
  omega

theorem accessBounds (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat)
    (ok : (access s p e old).ok = 1) (k : e.kind ≠ 2) :
    s.phase = 3 ∧ e.gen = s.gen ∧ e.seq = s.seq ∧ e.index < s.used ∧ e.index < 4 ∧
    e.value ≤ 255 := by
  rw [decision] at ok
  split at ok
  · rename_i h
    unfold permits at h
    omega
  · contradiction

def updated (s : Ledger.Slot) (e : Request) (i prior : Nat) : Nat :=
  if permits s e ∧ e.kind = 2 then 0
  else if permits s e ∧ e.kind = 1 ∧ e.index = i then e.value else prior

theorem fieldsExact (s : Ledger.Slot) (p : Payload) (e : Request) (old : Nat) :
    let r := access s p e old
    r.payload.b0 = updated s e 0 p.b0 ∧ r.payload.b1 = updated s e 1 p.b1 ∧
    r.payload.b2 = updated s e 2 p.b2 ∧ r.payload.b3 = updated s e 3 p.b3 ∧
    r.readback = (if permits s e ∧ e.kind = 0 then getByte p e.index else old) := by
  by_cases h : permits s e
  · have kinds : e.kind = 0 ∨ e.kind = 1 ∨ e.kind = 2 := by unfold permits at h; omega
    rcases kinds with k | k | k <;> simp [access, updated, h, k, putByte, zero]
  · simp [access, updated, h]

structure Cell where
  slot : Ledger.Slot
  payload : Payload
  wiped : Bool
  deriving DecidableEq, Repr

structure Outcome where
  ok : Nat
  readback : Nat
  cell : Cell
  deriving DecidableEq, Repr

def empty : Cell := ⟨Ledger.empty, zero, false⟩

def safe (c : Cell) : Prop :=
  Ledger.valid c.slot ∧ good c.payload ∧
  ((c.slot.phase = 0 ∨ c.slot.phase = 1) → c.payload = zero) ∧
  (c.wiped = true → c.slot.phase = 4 ∧ c.payload = zero)

def event (e : Request) : Ledger.Event := ⟨e.kind, e.gen, e.seq, e.value⟩

def gate (c : Cell) (e : Request) : Prop :=
  e.index = 0 ∧ (e.kind = 8 → c.wiped = true) ∧ Ledger.accepts c.slot (event e)

instance (c : Cell) (e : Request) : Decidable (gate c e) := by
  unfold gate
  infer_instance

def advance (c : Cell) (e : Request) : Outcome :=
  if gate c e then ⟨1, Ledger.limit, ⟨Ledger.step c.slot (event e), c.payload, false⟩⟩
  else ⟨0, Ledger.limit, c⟩

def operate (c : Cell) (op : Nat) (e : Request) : Outcome :=
  if op = 0 then advance c e
  else if op = 1 then
    let r := access c.slot c.payload e Ledger.limit
    ⟨r.ok, r.readback, ⟨c.slot, r.payload, if r.ok = 1 ∧ e.kind = 2 then true else c.wiped⟩⟩
  else ⟨0, Ledger.limit, c⟩

theorem initialSafe : safe empty := by
  refine ⟨Ledger.initialValid.1, ?_, fun _ => rfl, ?_⟩
  · simp [empty, good, zero]
  · simp [empty]

theorem cleanSource (s : Ledger.Slot) (e : Ledger.Event) (a : Ledger.accepts s e)
    (h : (Ledger.step s e).phase = 0 ∨ (Ledger.step s e).phase = 1) :
    s.phase = 0 ∨ s.phase = 1 ∨ e.kind = 8 := by
  rw [Ledger.step, ite_eq_left a] at h
  change Ledger.route s.phase e.kind = 0 ∨ Ledger.route s.phase e.kind = 1 at h
  unfold Ledger.route at h
  split at h <;> omega

theorem advanceSafe (c : Cell) (e : Request) (hc : safe c) : safe (advance c e).cell := by
  by_cases h : gate c e
  · rw [advance, ite_eq_left h]
    refine ⟨Ledger.preserves _ _ hc.1, hc.2.1, ?_, by simp⟩
    intro clean
    rcases cleanSource _ _ h.2.2 clean with f | p | wiped
    · exact hc.2.2.1 (Or.inl f)
    · exact hc.2.2.1 (Or.inr p)
    · exact (hc.2.2.2 (h.2.1 wiped)).2
  · simpa [advance, h] using hc

theorem receiptRequired (c : Cell) (e : Request) (h : c.wiped = false) (k : e.kind = 8) :
    advance c e = ⟨0, Ledger.limit, c⟩ := by
  have denied : ¬gate c e := by
    intro g
    have yes := g.2.1 k
    rw [h] at yes
    contradiction
  simp [advance, denied]

theorem operateSafe (c : Cell) (op : Nat) (e : Request) (hc : safe c) :
    safe (operate c op e).cell := by
  by_cases control : op = 0
  · simpa [operate, control] using advanceSafe c e hc
  by_cases data : op = 1
  · subst op
    by_cases a : permits c.slot e
    · have kinds : e.kind = 0 ∨ e.kind = 1 ∨ e.kind = 2 := by unfold permits at a; omega
      rcases kinds with k | k | k
      · simpa [operate, access, a, k] using hc
      · have busy : c.slot.phase = 3 := by unfold permits at a; omega
        have small : e.value ≤ 255 := by unfold permits at a; omega
        have noReceipt : c.wiped ≠ true := by
          intro old
          have phase := (hc.2.2.2 old).1
          omega
        have post : (operate c 1 e).cell =
            ⟨c.slot, putByte c.payload e.index e.value, c.wiped⟩ := by
          simp [operate, access, a, k]
        rw [post]
        refine ⟨hc.1, writeWidth _ _ _ hc.2.1 small, ?_, ?_⟩
        · intro phase
          change c.slot.phase = 0 ∨ c.slot.phase = 1 at phase
          omega
        · intro old
          exact False.elim (noReceipt old)
      · have phase := (eraseExact c.slot c.payload e Ledger.limit a k).1
        have post : (operate c 1 e).cell = ⟨c.slot, zero, true⟩ := by
          simp [operate, access, a, k]
        rw [post]
        exact ⟨hc.1, by simp [good, zero], fun _ => rfl, fun _ => ⟨phase, rfl⟩⟩
    · simpa [operate, access, a] using hc
  · simpa [operate, control, data] using hc

theorem freeIsZero (c : Cell) (op : Nat) (e : Request) (hc : safe c)
    (released : (operate c op e).cell.slot.phase = 0) :
    (operate c op e).cell.payload = zero :=
  (operateSafe c op e hc).2.2.1 (Or.inl released)

structure Pool where
  left : Cell
  right : Cell
  deriving DecidableEq, Repr

def initial : Pool := ⟨empty, empty⟩

def applyAt (b : Pool) (i op : Nat) (e : Request) : Pool × Nat × Nat :=
  match i with
  | 0 =>
    let r := operate b.left op e
    (⟨r.cell, b.right⟩, r.ok, r.readback)
  | 1 =>
    let r := operate b.right op e
    (⟨b.left, r.cell⟩, r.ok, r.readback)
  | _ => (b, 0, Ledger.limit)

theorem otherCell (b : Pool) (i op : Nat) (e : Request) :
    (i ≠ 0 → (applyAt b i op e).1.left = b.left) ∧
    (i ≠ 1 → (applyAt b i op e).1.right = b.right) := by
  unfold applyAt
  split <;> simp_all

theorem poolSafe (b : Pool) (i op : Nat) (e : Request) (hb : safe b.left ∧ safe b.right) :
    safe (applyAt b i op e).1.left ∧ safe (applyAt b i op e).1.right := by
  unfold applyAt
  split
  · exact ⟨operateSafe _ _ _ hb.1, hb.2⟩
  · exact ⟨hb.1, operateSafe _ _ _ hb.2⟩
  · exact hb

theorem reachable (xs : List (Nat × Nat × Request)) :
    let b := xs.foldl (fun b a => (applyAt b a.1 a.2.1 a.2.2).1) initial
    safe b.left ∧ safe b.right := by
  have run (ys : List (Nat × Nat × Request)) (p : Pool) (hp : safe p.left ∧ safe p.right) :
      let t := ys.foldl (fun b a => (applyAt b a.1 a.2.1 a.2.2).1) p
      safe t.left ∧ safe t.right := by
    induction ys generalizing p with
    | nil => exact hp
    | cons a ys ih => exact ih _ (poolSafe _ _ _ _ hp)
  exact run xs initial ⟨initialSafe, initialSafe⟩

theorem byteSuccess :
    access ⟨3,1,1,3⟩ zero ⟨1,1,1,2,255⟩ Ledger.limit = ⟨1,⟨0,0,255,0⟩,Ledger.limit⟩ := by decide

theorem paddingDenied :
    access ⟨3,1,1,3⟩ zero ⟨1,1,1,3,255⟩ Ledger.limit = ⟨0,zero,Ledger.limit⟩ := by decide

theorem paddingErased :
    access ⟨4,1,1,1⟩ ⟨1,2,3,4⟩ ⟨2,1,1,0,0⟩ 19 = ⟨1,zero,19⟩ := by decide

end Bytes
