import Std

namespace Range

abbrev max64 : Nat := 18446744073709551615

def commit {α : Type} (old : α) (result : Option α) : α :=
  result.getD old

theorem commitSuccess {α : Type} (old value : α) : commit old (some value) = value := rfl

theorem commitRefusal {α : Type} (old : α) : commit old none = old := rfl

theorem resultExact {α : Type} (g : Prop) [Decidable g] (x y : α) :
    (if g then some x else none) = some y ↔ g ∧ x = y := by
  by_cases h : g <;> simp [h]

def checkedAdd (x y : Nat) : Option Nat :=
  if x ≤ max64 ∧ y ≤ max64 - x then some (x + y) else none

def checkedMul (x y : Nat) : Option Nat :=
  if x ≤ max64 ∧ y ≤ max64 ∧ (y = 0 ∨ x ≤ max64 / y) then some (x * y) else none

theorem addExact (x y z : Nat) :
    checkedAdd x y = some z ↔ x + y ≤ max64 ∧ x + y = z := by
  rw [checkedAdd, resultExact]
  omega

theorem mulGuard (x y : Nat) : (y = 0 ∨ x ≤ max64 / y) ↔ x * y ≤ max64 := by
  by_cases h : y = 0
  · subst y
    simp
  · rw [Nat.le_div_iff_mul_le (Nat.pos_of_ne_zero h)]
    exact ⟨fun p => p.resolve_left h, Or.inr⟩

theorem mulExact (x y z : Nat) :
    checkedMul x y = some z ↔ (x ≤ max64 ∧ y ≤ max64 ∧ x * y ≤ max64) ∧ x * y = z := by
  rw [checkedMul, resultExact, mulGuard]

def pad (x a : Nat) : Nat :=
  if x % a = 0 then 0 else a - x % a

def position (x a : Nat) : Nat := x + pad x a

def alignUp (x a : Nat) : Option Nat :=
  if 0 < a ∧ a ≤ max64 ∧ x ≤ max64 ∧ pad x a ≤ max64 - x then
    some (position x a)
  else none

theorem padBound (x a : Nat) (ha : 0 < a) : pad x a < a := by
  unfold pad
  split <;> omega

theorem nextMultiple (x a : Nat) (ha : 0 < a) (h : x % a ≠ 0) :
    position x a = a * (x / a + 1) := by
  have rem := Nat.mod_lt x ha
  have eq := Nat.mod_add_div x a
  rw [position, pad, ite_eq_right h, Nat.mul_add, Nat.mul_one]
  omega

theorem positionAligned (x a : Nat) (ha : 0 < a) : position x a % a = 0 := by
  by_cases h : x % a = 0
  · simp [position, pad, h]
  · rw [nextMultiple x a ha h, Nat.mul_mod_right]

theorem positionLeast (x a y : Nat) (ha : 0 < a) (lo : x ≤ y) (aligned : y % a = 0) :
    position x a ≤ y := by
  by_cases h : x % a = 0
  · simpa [position, pad, h] using lo
  · have hy : a * (y / a) = y := by
      have eq := Nat.mod_add_div y a
      omega
    have ne : x ≠ y := by
      intro e
      rw [e] at h
      exact h aligned
    have lt : x / a < y / a := by
      apply (Nat.div_lt_iff_lt_mul ha).2
      rw [Nat.mul_comm, hy]
      omega
    rw [nextMultiple x a ha h]
    exact Nat.le_trans (Nat.mul_le_mul_left a lt) (Nat.le_of_eq hy)

theorem alignExact (x a z : Nat) :
    alignUp x a = some z ↔ 0 < a ∧ a ≤ max64 ∧ position x a ≤ max64 ∧ position x a = z := by
  rw [alignUp, resultExact]
  unfold position
  omega

theorem alignBounds (x a z : Nat) (h : alignUp x a = some z) :
    x ≤ z ∧ z ≤ max64 ∧ z - x < a ∧ z % a = 0 := by
  obtain ⟨ha, _, bound, rfl⟩ := (alignExact x a z).1 h
  refine ⟨Nat.le_add_right _ _, bound, ?_, positionAligned x a ha⟩
  have d := padBound x a ha
  unfold position
  omega

structure Span where
  lo : Nat
  hi : Nat
  deriving DecidableEq, Repr

structure Plan where
  left : Span
  body : Span
  right : Span
  deriving DecidableEq, Repr

def valid (s : Span) : Prop := s.lo ≤ s.hi ∧ s.hi ≤ max64

instance (s : Span) : Decidable (valid s) := by
  unfold valid
  infer_instance

def bytes (s : Span) : Nat := s.hi - s.lo

def contains (s : Span) (x : Nat) : Prop := s.lo ≤ x ∧ x < s.hi

def fits (s : Span) (n a : Nat) : Prop :=
  valid s ∧ 0 < n ∧ 0 < a ∧ a ≤ max64 ∧
  pad s.lo a ≤ bytes s ∧ n ≤ bytes s - pad s.lo a

instance (s : Span) (n a : Nat) : Decidable (fits s n a) := by
  unfold fits
  infer_instance

def pieces (s : Span) (n a : Nat) : Plan :=
  let p := position s.lo a
  let q := p + n
  ⟨⟨s.lo, p⟩, ⟨p, q⟩, ⟨q, s.hi⟩⟩

def carve (s : Span) (n a : Nat) : Option Plan :=
  if fits s n a then some (pieces s n a) else none

def merge (l r : Span) : Option Span :=
  if valid l ∧ valid r ∧ l.hi = r.lo then some ⟨l.lo, r.hi⟩ else none

theorem fitsExact (s : Span) (n a : Nat) :
    fits s n a ↔ valid s ∧ 0 < n ∧ 0 < a ∧ a ≤ max64 ∧ position s.lo a + n ≤ s.hi := by
  unfold fits valid bytes position
  omega

theorem carveExact (s : Span) (n a : Nat) (p : Plan) :
    carve s n a = some p ↔ fits s n a ∧ pieces s n a = p := by
  rw [carve, resultExact]

theorem carveRefusal (s : Span) (n a : Nat) (old : Plan) (h : ¬fits s n a) :
    carve s n a = none ∧ commit old (carve s n a) = old := by
  rw [carve, ite_eq_right h]
  exact ⟨rfl, rfl⟩

theorem carveComplete (s : Span) (n a y : Nat) (hs : valid s) (hn : 0 < n)
    (ha : 0 < a) (width : a ≤ max64) (lo : s.lo ≤ y) (aligned : y % a = 0)
    (room : y + n ≤ s.hi) : carve s n a = some (pieces s n a) := by
  have least := positionLeast s.lo a y ha lo aligned
  apply (carveExact _ _ _ _).2
  exact ⟨(fitsExact s n a).2 ⟨hs, hn, ha, width, by omega⟩, rfl⟩

theorem carveArithmetic (s : Span) (n a : Nat) (p : Plan) (h : carve s n a = some p) :
    alignUp s.lo a = some p.body.lo ∧ checkedAdd p.body.lo n = some p.body.hi := by
  obtain ⟨fit, rfl⟩ := (carveExact s n a p).1 h
  obtain ⟨hs, _, ha, width, room⟩ := (fitsExact s n a).1 fit
  have stop := Nat.le_trans room hs.2
  have start := Nat.le_trans (Nat.le_add_right (position s.lo a) n) stop
  rw [alignExact, addExact]
  exact ⟨⟨ha, width, start, rfl⟩, ⟨stop, rfl⟩⟩

theorem carveLayout (s : Span) (n a : Nat) (p : Plan) (h : carve s n a = some p) :
    valid p.left ∧ valid p.body ∧ valid p.right ∧ p.body.lo % a = 0 ∧
    bytes p.left = pad s.lo a ∧ bytes p.left < a ∧ bytes p.body = n ∧ 0 < n ∧
    bytes p.left + bytes p.body + bytes p.right = bytes s := by
  obtain ⟨fit, rfl⟩ := (carveExact s n a p).1 h
  obtain ⟨hs, hn, ha, _, room⟩ := (fitsExact s n a).1 fit
  have bound := padBound s.lo a ha
  have aligned := positionAligned s.lo a ha
  unfold valid at hs
  unfold position at room aligned
  simp only [pieces, valid, bytes, position]
  omega

theorem carvePartition (s : Span) (n a x : Nat) (p : Plan) (h : carve s n a = some p) :
    (contains s x ↔ contains p.left x ∨ contains p.body x ∨ contains p.right x) ∧
    ¬(contains p.left x ∧ contains p.body x) ∧ ¬(contains p.left x ∧ contains p.right x) ∧
    ¬(contains p.body x ∧ contains p.right x) := by
  obtain ⟨fit, rfl⟩ := (carveExact s n a p).1 h
  have room := (fitsExact s n a).1 fit
  unfold position at room
  simp only [pieces, contains, position]
  omega

theorem mergeExact (l r s : Span) :
    merge l r = some s ↔ (valid l ∧ valid r ∧ l.hi = r.lo) ∧ (⟨l.lo, r.hi⟩ : Span) = s := by
  rw [merge, resultExact]

theorem mergeRefusal (l r old : Span) (h : ¬(valid l ∧ valid r ∧ l.hi = r.lo)) :
    merge l r = none ∧ commit old (merge l r) = old := by
  rw [merge, ite_eq_right h]
  exact ⟨rfl, rfl⟩

theorem mergePartition (l r s : Span) (x : Nat) (h : merge l r = some s) :
    valid s ∧ bytes s = bytes l + bytes r ∧
    (contains s x ↔ contains l x ∨ contains r x) ∧ ¬(contains l x ∧ contains r x) := by
  obtain ⟨ok, rfl⟩ := (mergeExact l r s).1 h
  unfold valid at ok
  simp only [valid, bytes, contains]
  omega

theorem carveRestores (s : Span) (n a : Nat) (p : Plan) (h : carve s n a = some p) :
    ∃ front, merge p.left p.body = some front ∧ merge front p.right = some s := by
  obtain ⟨hl, hb, hr, _⟩ := carveLayout s n a p h
  obtain ⟨_, rfl⟩ := (carveExact s n a p).1 h
  have hf : valid ⟨s.lo, position s.lo a + n⟩ :=
    ⟨Nat.le_trans hl.1 hb.1, hb.2⟩
  refine ⟨⟨s.lo, position s.lo a + n⟩, ?_, ?_⟩
  · exact (mergeExact _ _ _).2 ⟨⟨hl, hb, rfl⟩, rfl⟩
  · exact (mergeExact _ _ _).2 ⟨⟨hf, hr, rfl⟩, rfl⟩

theorem arithmeticExamples :
    checkedAdd (max64 - 1) 1 = some max64 ∧ checkedMul max64 1 = some max64 ∧
    checkedMul max64 0 = some 0 ∧ checkedAdd max64 1 = none ∧
    checkedMul 4294967296 4294967296 = none := by decide

theorem alignExamples :
    alignUp 12 6 = some 12 ∧ alignUp 13 6 = some 18 ∧
    alignUp max64 2 = none ∧ alignUp 8 0 = none := by decide

theorem carveExamples :
    carve ⟨3, 23⟩ 7 8 = some ⟨⟨3, 8⟩, ⟨8, 15⟩, ⟨15, 23⟩⟩ ∧
    carve ⟨8, 16⟩ 8 8 = some ⟨⟨8, 8⟩, ⟨8, 16⟩, ⟨16, 16⟩⟩ := by decide

theorem invalidExamples :
    carve ⟨3, 14⟩ 7 8 = none ∧ carve ⟨4, 3⟩ 1 1 = none ∧
    carve ⟨0, 4⟩ 0 1 = none ∧ carve ⟨0, 4⟩ 1 0 = none ∧
    merge ⟨0, 4⟩ ⟨3, 8⟩ = none ∧ merge ⟨0, 4⟩ ⟨5, 8⟩ = none := by decide

end Range
