import Range

namespace Range

/-- A decision plus a frame for the complete output object. -/
def contract {α : Type} (g : Prop) (value old : α) (ret : Nat) (out : α) : Prop :=
  (ret = 0 ∨ ret = 1) ∧ (ret = 1 ↔ g) ∧
    (ret = 0 → out = old) ∧ (ret = 1 → out = value)

def represents {α : Type} (r : Option α) (old : α) (ret : Nat) (out : α) : Prop :=
  ret = (if r.isSome then 1 else 0) ∧ out = commit old r

theorem contractExact {α : Type} (g : Prop) [Decidable g] (v old : α) (r : Nat) (t : α) :
    contract g v old r t ↔ represents (if g then some v else none) old r t := by
  by_cases h : g
  · simp only [contract, represents, h, ite_true, iff_true, commitSuccess]
    constructor
    · rintro ⟨_, eq, _, ho⟩
      exact ⟨eq, ho eq⟩
    · rintro ⟨rfl, rfl⟩
      simp
  · simp only [contract, represents, h, ite_false, iff_false, commitRefusal]
    constructor
    · rintro ⟨hr, hn, hk, _⟩
      have z := hr.resolve_right hn
      exact ⟨z, hk z⟩
    · rintro ⟨rfl, rfl⟩
      simp

theorem addRelation (x y old r t : Nat) (hx : x ≤ max64) :
    contract (y ≤ max64 - x) (x+y) old r t ↔ represents (checkedAdd x y) old r t := by
  rw [checkedAdd, contractExact]
  simp [hx]

theorem mulRelation (x y old r t : Nat) (hx : x ≤ max64) (hy : y ≤ max64) :
    contract (y = 0 ∨ x ≤ max64 / y) (x*y) old r t ↔ represents (checkedMul x y) old r t := by
  rw [checkedMul, contractExact]
  simp [hx, hy]

theorem alignRelation (x a old r t : Nat) (hx : x ≤ max64) (ha : a ≤ max64) :
    contract (0 < a ∧ pad x a ≤ max64 - x) (position x a) old r t ↔
    represents (alignUp x a) old r t := by
  rw [alignUp, contractExact]
  simp [hx, ha]

theorem carveRelation (s : Span) (n a : Nat) (old : Plan) (r : Nat) (t : Plan)
    (hs : s.hi ≤ max64) (ha : a ≤ max64) :
    contract (s.lo ≤ s.hi ∧ 0 < n ∧ 0 < a ∧ position s.lo a + n ≤ s.hi)
      (pieces s n a) old r t ↔ represents (carve s n a) old r t := by
  rw [carve, contractExact]
  simp [fitsExact, valid, hs, ha]

theorem mergeRelation (l u old : Span) (r : Nat) (t : Span)
    (hl : l.hi ≤ max64) (hu : u.hi ≤ max64) :
    contract (l.lo ≤ l.hi ∧ u.lo ≤ u.hi ∧ l.hi = u.lo) ⟨l.lo,u.hi⟩ old r t ↔
    represents (merge l u) old r t := by
  rw [merge, contractExact]
  simp [valid, hl, hu]

end Range

namespace Range

inductive Clause where
  | status | decision | refusal | success

def clauses := [Clause.status, .decision, .refusal, .success]

def Clause.holds {α : Type} (g : Prop) (value old : α) (r : Nat) (t : α) : Clause → Prop
  | .status => r = 0 ∨ r = 1
  | .decision => r = 1 ↔ g
  | .refusal => r = 0 → t = old
  | .success => r = 1 → t = value

theorem clausesExact {α : Type} (g : Prop) (v old : α) (r : Nat) (t : α) :
    (∀ c ∈ clauses, c.holds g v old r t) ↔ contract g v old r t := by
  simp [clauses, Clause.holds, contract]

theorem overflowWitness : represents (checkedAdd max64 1) 41 0 41 ∧ (41 : Nat) ≠ 0 := by
  unfold represents
  decide

end Range
